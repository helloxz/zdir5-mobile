package pro.zdir.mobile

import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.lang.ref.WeakReference
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Main Flutter activity preserving [AudioServiceFragmentActivity] for
 * background audio playback and `local_auth` biometric prompts, while bridging
 * incoming Android `ACTION_SEND` / `ACTION_SEND_MULTIPLE` share intents into
 * Flutter via a lightweight streaming-copy [MethodChannel].
 *
 * Because [AudioServiceFragmentActivity] supplies a cached [FlutterEngine] via
 * `getCachedEngineId()`, Flutter intentionally skips `configureFlutterEngine()`.
 * Therefore the share channel and engine-scoped readiness state are attached
 * directly to [AudioServicePlugin.getFlutterEngine] right after
 * `super.onCreate` (without touching `FlutterFragment.getFlutterEngine()`,
 * whose delegate is still null until the async FragmentTransaction attaches).
 */
class MainActivity : AudioServiceFragmentActivity() {
    companion object {
        private const val SHARE_CHANNEL = "pro.zdir.mobile/share_inbox"
        private const val STAGING_DIR_NAME = "zdir5_share_inbox"
        private const val EXTRA_HANDLED = "pro.zdir.mobile.SHARE_HANDLED"
        private const val STREAM_BUFFER_BYTES = 64 * 1024

        private val mainHandler = Handler(Looper.getMainLooper())
        private val ioExecutor = Executors.newSingleThreadExecutor()

        private var boundEngineRef: WeakReference<FlutterEngine>? = null
        private var shareChannel: MethodChannel? = null
        private var flutterReady: Boolean = false
        private val pendingBatches = ArrayDeque<Map<String, Any?>>()

        private fun ensureShareChannel(engine: FlutterEngine) {
            if (boundEngineRef?.get() === engine && shareChannel != null) {
                return
            }
            boundEngineRef = WeakReference(engine)
            flutterReady = false
            shareChannel = MethodChannel(
                engine.dartExecutor.binaryMessenger,
                SHARE_CHANNEL,
            ).also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "getInitialSharedBatch" -> {
                            flutterReady = true
                            val first = pendingBatches.removeFirstOrNull()
                            result.success(first)
                            // Deliver any additional queued batches immediately after.
                            while (pendingBatches.isNotEmpty()) {
                                val next = pendingBatches.removeFirst()
                                channel.invokeMethod("onSharedBatch", next)
                            }
                        }
                        else -> result.notImplemented()
                    }
                }
            }
        }

        private fun dispatchBatchOnMain(payload: Map<String, Any?>) {
            mainHandler.post {
                val channel = shareChannel
                if (flutterReady && channel != null) {
                    channel.invokeMethod("onSharedBatch", payload)
                } else {
                    pendingBatches.addLast(payload)
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // AudioServiceFragmentActivity.onCreate() already provisions the cached
        // engine before FlutterFragmentActivity.onCreate(). Attach the share
        // MethodChannel via AudioServicePlugin.getFlutterEngine(this) right
        // after super.onCreate — never via `flutterEngine` (`FlutterFragment`
        // is committed asynchronously, so its delegate is still null here).
        // Because Dart channel callbacks execute on the main Looper, binding
        // here before onCreate returns is race-free.
        super.onCreate(savedInstanceState)
        ensureShareChannel(AudioServicePlugin.getFlutterEngine(this))
        handleIncomingIntent(intent)
    }

    override fun onPostResume() {
        super.onPostResume()
        // Trigger a layout pass after resuming so a recreated Activity
        // re-attaching to a surviving cached FlutterEngine refreshes its
        // surface instead of lingering on the blank NormalTheme background.
        window?.decorView?.post {
            window?.decorView?.requestLayout()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        ensureShareChannel(AudioServicePlugin.getFlutterEngine(this))
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        val action = intent.action ?: return
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) {
            return
        }
        if (intent.getBooleanExtra(EXTRA_HANDLED, false)) {
            return
        }
        intent.putExtra(EXTRA_HANDLED, true)

        val uris = extractUris(intent, action)
        if (uris.isEmpty()) {
            return
        }

        // Copy content:// URIs off the UI thread using a 64 KiB stream buffer
        // so large videos never cause ANRs or OOMs, and permissions remain
        // valid even after the source app closes.
        val batchId = UUID.randomUUID().toString()
        val stagingRoot = File(cacheDir, "$STAGING_DIR_NAME/$batchId")
        val fallbackMime = intent.type
        val resolver = applicationContext.contentResolver
        val ownPackage = applicationContext.packageName

        ioExecutor.execute {
            val stagedFiles = stageUris(
                resolver = resolver,
                uris = uris,
                stagingDir = stagingRoot,
                fallbackMime = fallbackMime,
                ownPackage = ownPackage,
            )
            if (stagedFiles.isEmpty()) {
                stagingRoot.deleteRecursively()
                return@execute
            }

            val payload = mapOf<String, Any?>(
                "batchId" to batchId,
                "files" to stagedFiles,
            )
            dispatchBatchOnMain(payload)
        }
    }

    private fun extractUris(intent: Intent, action: String): List<Uri> {
        val collected = LinkedHashSet<Uri>()

        if (action == Intent.ACTION_SEND) {
            val single = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
            if (single != null) {
                collected.add(single)
            }
        } else if (action == Intent.ACTION_SEND_MULTIPLE) {
            val list = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            }
            if (list != null) {
                collected.addAll(list)
            }
        }

        // Fallback to ClipData for OEM galleries that attach URIs there.
        val clip = intent.clipData
        if (collected.isEmpty() && clip != null) {
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i)?.uri?.let { collected.add(it) }
            }
        }

        return collected.toList()
    }

    private fun isAllowedSharedUri(uri: Uri, ownPackage: String): Boolean {
        // Strictly allow external `content://` providers. Reject `file://` and
        // `android.resource://` URIs so malicious apps cannot abuse
        // ContentResolver.openInputStream() to read Zdir5's own private sandbox
        // files or special device files such as /dev/zero.
        if (!ContentResolver.SCHEME_CONTENT.equals(uri.scheme, ignoreCase = true)) {
            return false
        }
        val rawAuthority = uri.authority?.trim()?.lowercase()
        if (rawAuthority.isNullOrEmpty()) {
            return false
        }
        // Strip optional multi-user / work-profile `<userId>@` prefix before
        // checking whether the provider belongs to Zdir5 itself.
        val hostAuthority = rawAuthority.substringAfterLast('@')
        val pkg = ownPackage.lowercase()
        if (hostAuthority.isEmpty() || hostAuthority == pkg || hostAuthority.startsWith("$pkg.")) {
            return false
        }
        return true
    }

    private fun stageUris(
        resolver: ContentResolver,
        uris: List<Uri>,
        stagingDir: File,
        fallbackMime: String?,
        ownPackage: String,
    ): List<Map<String, Any?>> {
        if (!stagingDir.exists() && !stagingDir.mkdirs()) {
            return emptyList()
        }
        val canonicalRoot = try {
            stagingDir.canonicalPath
        } catch (_: Exception) {
            return emptyList()
        }
        val canonicalPrefix = canonicalRoot + File.separator

        val usedNames = HashSet<String>()
        val results = ArrayList<Map<String, Any?>>(uris.size)

        for ((index, uri) in uris.withIndex()) {
            if (!isAllowedSharedUri(uri, ownPackage)) {
                continue
            }
            val mimeType = resolver.getType(uri) ?: fallbackMime
            val rawName = resolveDisplayName(resolver, uri, mimeType, index)
            val safeName = deduplicateName(sanitizeFileName(rawName), usedNames)
            val destFile = File(stagingDir, safeName)
            val canonicalDest = try {
                destFile.canonicalPath
            } catch (_: Exception) {
                continue
            }
            if (!canonicalDest.startsWith(canonicalPrefix)) {
                continue
            }

            val copied = try {
                resolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(destFile).use { output ->
                        val buffer = ByteArray(STREAM_BUFFER_BYTES)
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                        }
                        output.flush()
                    }
                    true
                } ?: false
            } catch (_: Exception) {
                destFile.delete()
                false
            }

            if (copied && destFile.exists()) {
                results.add(
                    mapOf(
                        "path" to destFile.absolutePath,
                        "name" to safeName,
                        "size" to destFile.length(),
                        "mimeType" to mimeType,
                    ),
                )
            }
        }

        return results
    }

    private fun resolveDisplayName(
        resolver: android.content.ContentResolver,
        uri: Uri,
        mimeType: String?,
        index: Int,
    ): String {
        var name: String? = null
        if (uri.scheme == "content") {
            try {
                resolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            name = cursor.getString(idx)
                        }
                    }
                }
            } catch (_: Exception) {
                // Ignore provider query failures and fall back to URI path.
            }
        }

        if (name.isNullOrBlank()) {
            name = uri.lastPathSegment?.substringAfterLast('/')
        }
        val resolved = name
        if (resolved.isNullOrBlank()) {
            val ext = mimeType?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
            return if (!ext.isNullOrBlank()) {
                "shared_${index + 1}.$ext"
            } else {
                "shared_${index + 1}"
            }
        }
        if (!resolved.contains('.') && !mimeType.isNullOrBlank()) {
            val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType)
            if (!ext.isNullOrBlank()) {
                return "$resolved.$ext"
            }
        }
        return resolved
    }

    private fun sanitizeFileName(raw: String): String {
        val trimmed = raw.trim().replace('/', '_').replace('\\', '_')
        val cleaned = trimmed.replace(Regex("[\\x00-\\x1F]"), "")
        return if (cleaned.isEmpty() || cleaned == "." || cleaned == "..") {
            "shared_file"
        } else {
            cleaned
        }
    }

    private fun deduplicateName(name: String, used: MutableSet<String>): String {
        if (used.add(name)) return name
        val dot = name.lastIndexOf('.')
        val base = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var counter = 2
        while (true) {
            val candidate = "${base}_$counter$ext"
            if (used.add(candidate)) return candidate
            counter++
        }
    }
}
