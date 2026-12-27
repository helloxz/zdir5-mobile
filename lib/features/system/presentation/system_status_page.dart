import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/router/app_destinations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/models/system_status_models.dart';
import '../../../shared/utils/formatters.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import 'system_status_controller.dart';

/// Administrator-only live server telemetry screen backed by
/// `GET /api/v1/system/status`.
///
/// Auto-refreshes every 5 seconds exclusively while visible in the foreground
/// and cancels any in-flight request when navigated away or backgrounded.
class SystemStatusPage extends ConsumerStatefulWidget {
  const SystemStatusPage({super.key});

  @override
  ConsumerState<SystemStatusPage> createState() => _SystemStatusPageState();
}

class _SystemStatusPageState extends ConsumerState<SystemStatusPage>
    with WidgetsBindingObserver {
  late final SystemStatusController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(systemStatusControllerProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_controller.startPolling());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.startPolling());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _controller.stopPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.stopPolling();
    super.dispose();
  }

  static Color _usageColor(double percent, CloudAirTokens tokens) {
    if (percent >= 90) return tokens.danger;
    if (percent >= 75) return tokens.warning;
    return tokens.brand;
  }

  static String _formatClock(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
  }

  static String _formatUptime(int seconds, Locale locale) {
    final isZh = locale.languageCode.startsWith('zh');
    if (seconds <= 0) return isZh ? '刚刚启动' : 'Just started';
    final days = seconds ~/ 86400;
    final hours = (seconds % 86400) ~/ 3600;
    final mins = (seconds % 3600) ~/ 60;
    if (days > 0) {
      return isZh ? '$days 天 $hours 小时' : '${days}d ${hours}h';
    }
    if (hours > 0) {
      return isZh ? '$hours 小时 $mins 分钟' : '${hours}h ${mins}m';
    }
    if (mins > 0) {
      return isZh ? '$mins 分钟' : '${mins}m';
    }
    return isZh ? '$seconds 秒' : '${seconds}s';
  }

  static String _formatCores(double value) {
    if (value == value.roundToDouble()) {
      return value.round().toString();
    }
    return value.toStringAsFixed(1);
  }

  String _serviceLabel(String id, AppLocalizations l10n) {
    return switch (id) {
      'downloads' => l10n.systemStatusServiceDownloads,
      'transfers' => l10n.systemStatusServiceTransfers,
      'tunnel' => l10n.systemStatusServiceTunnel,
      _ => id,
    };
  }

  (String, Color) _serviceStateInfo(
    String state,
    AppLocalizations l10n,
    CloudAirTokens tokens,
  ) {
    return switch (state) {
      'running' => (l10n.systemStatusStateRunning, tokens.successDot),
      'idle' => (l10n.systemStatusStateIdle, tokens.brand),
      'stopped' => (l10n.systemStatusStateStopped, tokens.warning),
      'not_installed' => (
        l10n.systemStatusStateNotInstalled,
        tokens.inkTertiary,
      ),
      _ => (l10n.systemStatusStateUnavailable, tokens.inkTertiary),
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final state = ref.watch(systemStatusControllerProvider);

    final size = MediaQuery.sizeOf(context);
    final isTabletLandscape = size.shortestSide >= AppConstants.phoneMaxWidth &&
        size.width >= AppConstants.tabletPortraitMaxWidth;
    final showBack = !isTabletLandscape;

    final statusSubtitleParts = <String>[
      state.autoRefresh
          ? l10n.systemStatusAutoRefreshOn
          : l10n.systemStatusAutoRefreshPaused,
      if (state.lastUpdatedAt != null)
        l10n.systemStatusUpdatedAt(_formatClock(state.lastUpdatedAt!)),
    ];

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                if (showBack) ...[
                  IconButton(
                    onPressed: () =>
                        context.go(AppDestination.manage.routePath),
                    icon: const Icon(LucideIcons.chevronLeft, size: 22),
                    tooltip: l10n.navManage,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.navSystemStatus,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: tokens.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: state.autoRefresh
                                  ? tokens.successDot
                                  : tokens.inkTertiary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              statusSubtitleParts.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.inkSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: state.autoRefresh
                      ? l10n.systemStatusAutoRefreshPaused
                      : l10n.systemStatusAutoRefreshOn,
                  onPressed: _controller.toggleAutoRefresh,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    state.autoRefresh ? LucideIcons.pause : LucideIcons.play,
                    size: 18,
                    color: tokens.inkSecondary,
                  ),
                ),
                IconButton(
                  tooltip: l10n.retryAction,
                  onPressed: state.refreshing || state.loading
                      ? null
                      : () => _controller.refresh(),
                  visualDensity: VisualDensity.compact,
                  icon: state.refreshing
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.brand,
                          ),
                        )
                      : Icon(
                          LucideIcons.refreshCw,
                          size: 18,
                          color: tokens.inkSecondary,
                        ),
                ),
              ],
            ),
          ),

          Expanded(
            child: _buildBody(
              context: context,
              tokens: tokens,
              l10n: l10n,
              locale: locale,
              state: state,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required CloudAirTokens tokens,
    required AppLocalizations l10n,
    required Locale locale,
    required SystemStatusState state,
  }) {
    if (state.loading && !state.hasData) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2.4),
      );
    }

    if (!state.hasData && state.errorKey != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.circleAlert, size: 36, color: tokens.danger),
              const SizedBox(height: 12),
              Text(
                BackendErrorMapper.translate(state.errorKey!, locale),
                textAlign: TextAlign.center,
                style: TextStyle(color: tokens.inkSecondary),
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: () => _controller.refresh(),
                icon: const Icon(LucideIcons.refreshCw, size: 15),
                label: Text(l10n.retryAction),
              ),
            ],
          ),
        ),
      );
    }

    final snapshot = state.snapshot;
    if (snapshot == null) {
      return const SizedBox.shrink();
    }

    return RefreshIndicator(
      onRefresh: () => _controller.refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (state.errorKey != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.triangleAlert, size: 15, color: tokens.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      BackendErrorMapper.translate(state.errorKey!, locale),
                      style: TextStyle(fontSize: 12, color: tokens.warning),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 1. Live Resources (CPU, Memory, Load)
          _SectionLabel(label: l10n.systemStatusResourcesSection),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildCpuCard(
                  tokens: tokens,
                  l10n: l10n,
                  cpu: snapshot.cpu,
                  fallbackCores: snapshot.host.cpuCores,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMemoryCard(
                  tokens: tokens,
                  l10n: l10n,
                  memory: snapshot.memory,
                ),
              ),
            ],
          ),
          if (snapshot.load != null) ...[
            const SizedBox(height: 10),
            _buildLoadCard(
              tokens: tokens,
              l10n: l10n,
              load: snapshot.load!,
            ),
          ],

          // 2. Disk Storage
          const SizedBox(height: 18),
          _SectionLabel(label: l10n.systemStatusDisksSection),
          const SizedBox(height: 8),
          _buildDisksCard(tokens: tokens, l10n: l10n, disks: snapshot.disks),

          // 3. Process & Managed Services
          if (snapshot.process != null || snapshot.services.isNotEmpty) ...[
            const SizedBox(height: 18),
            _SectionLabel(label: l10n.systemStatusProcessSection),
            const SizedBox(height: 8),
            _buildProcessAndServicesCard(
              tokens: tokens,
              l10n: l10n,
              process: snapshot.process,
              services: snapshot.services,
            ),
          ],

          // 4. Server & Host Overview
          const SizedBox(height: 18),
          _SectionLabel(label: l10n.systemStatusOverviewSection),
          const SizedBox(height: 8),
          _buildOverviewCard(
            tokens: tokens,
            l10n: l10n,
            locale: locale,
            snapshot: snapshot,
          ),
        ],
      ),
    );
  }

  Widget _buildCpuCard({
    required CloudAirTokens tokens,
    required AppLocalizations l10n,
    required SystemCpuInfo? cpu,
    required int fallbackCores,
  }) {
    final percent = cpu?.usagePercent;
    final barColor =
        percent != null ? _usageColor(percent, tokens) : tokens.inkTertiary;
    final scopeLabel = cpu == null
        ? null
        : (cpu.isContainerScope
            ? l10n.systemStatusScopeContainer
            : l10n.systemStatusScopeHost);

    final String footerText;
    if (cpu == null) {
      footerText = l10n.systemStatusUnavailable;
    } else if (cpu.isContainerScope && cpu.limitCores > 0) {
      footerText = l10n.systemStatusCpuLimitCores(_formatCores(cpu.limitCores));
    } else {
      final cores = cpu.cores > 0 ? cpu.cores : fallbackCores;
      footerText = l10n.systemStatusArchCores('', cores).replaceFirst(' · ', '');
    }

    return CloudAirCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.cpu, size: 15, color: tokens.brand),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.systemStatusCpu,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              if (scopeLabel != null)
                _ScopePill(
                  label: scopeLabel,
                  highlighted: cpu!.isContainerScope,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            percent != null ? '${percent.toStringAsFixed(1)}%' : '--',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: tokens.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          _MetricProgressBar(
            ratio: (percent ?? 0) / 100.0,
            color: barColor,
          ),
          const SizedBox(height: 8),
          Text(
            footerText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: tokens.inkSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMemoryCard({
    required CloudAirTokens tokens,
    required AppLocalizations l10n,
    required SystemMemoryInfo? memory,
  }) {
    final percent = memory?.usedPercent;
    final barColor =
        percent != null ? _usageColor(percent, tokens) : tokens.inkTertiary;
    final scopeLabel = memory == null
        ? null
        : (memory.isContainerScope
            ? l10n.systemStatusScopeContainer
            : l10n.systemStatusScopeHost);

    final footerText = memory != null
        ? '${Formatters.fileSize(memory.used)} / ${Formatters.fileSize(memory.total)}'
        : l10n.systemStatusUnavailable;

    return CloudAirCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.memoryStick, size: 15, color: tokens.brand),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.systemStatusMemory,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.inkSecondary,
                  ),
                ),
              ),
              if (scopeLabel != null)
                _ScopePill(
                  label: scopeLabel,
                  highlighted: memory!.isContainerScope,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            percent != null ? '${percent.toStringAsFixed(1)}%' : '--',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: tokens.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          _MetricProgressBar(
            ratio: (percent ?? 0) / 100.0,
            color: barColor,
          ),
          const SizedBox(height: 8),
          Text(
            footerText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: tokens.inkSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadCard({
    required CloudAirTokens tokens,
    required AppLocalizations l10n,
    required SystemLoadInfo load,
  }) {
    return CloudAirCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(LucideIcons.activity, size: 16, color: tokens.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.systemStatusLoad,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.ink,
                  ),
                ),
                Text(
                  l10n.systemStatusLoadHint,
                  style: TextStyle(fontSize: 11, color: tokens.inkSecondary),
                ),
              ],
            ),
          ),
          Text(
            '${load.load1.toStringAsFixed(2)}  ·  ${load.load5.toStringAsFixed(2)}  ·  ${load.load15.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: tokens.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisksCard({
    required CloudAirTokens tokens,
    required AppLocalizations l10n,
    required List<SystemDiskInfo> disks,
  }) {
    if (disks.isEmpty) {
      return CloudAirCard(
        padding: const EdgeInsets.all(16),
        child: Text(
          l10n.systemStatusDisksEmpty,
          style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
        ),
      );
    }

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < disks.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 14, endIndent: 14, color: tokens.hairline),
            Padding(
              padding: const EdgeInsets.all(14),
              child: _DiskRow(
                disk: disks[i],
                barColor: _usageColor(disks[i].usedPercent, tokens),
                freeLabel: l10n.systemStatusDiskFree(
                  Formatters.fileSize(disks[i].available),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProcessAndServicesCard({
    required CloudAirTokens tokens,
    required AppLocalizations l10n,
    required SystemProcessInfo? process,
    required List<SystemManagedServiceInfo> services,
  }) {
    final rows = <Widget>[];

    if (process != null) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: tokens.brandSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(LucideIcons.server, size: 16, color: tokens.brand),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.systemStatusZdirProcess,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.systemStatusProcessMeta(
                        Formatters.fileSize(process.heapAlloc),
                        process.goroutines,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tokens.inkSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Formatters.fileSize(process.rss),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (process.rssPercent > 0)
                    Text(
                      '${process.rssPercent.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 11,
                        color: tokens.inkSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    for (final svc in services) {
      final (stateText, dotColor) = _serviceStateInfo(svc.state, l10n, tokens);
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: dotColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _serviceLabel(svc.id, l10n),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      svc.processCount > 1
                          ? '$stateText · ${svc.processCount}'
                          : stateText,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (svc.rss > 0) ...[
                const SizedBox(width: 8),
                Text(
                  Formatters.fileSize(svc.rss),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tokens.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 56, color: tokens.hairline),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _buildOverviewCard({
    required CloudAirTokens tokens,
    required AppLocalizations l10n,
    required Locale locale,
    required SystemStatusSnapshot snapshot,
  }) {
    final versionText = snapshot.goVersion.isNotEmpty
        ? '${snapshot.version} (${snapshot.goVersion})'
        : (snapshot.version.isNotEmpty ? snapshot.version : '-');
    final archCores = snapshot.host.arch.isNotEmpty
        ? l10n.systemStatusArchCores(snapshot.host.arch, snapshot.host.cpuCores)
        : '${snapshot.host.cpuCores}';

    final cpuDisplay = snapshot.host.cpuModel.isNotEmpty
        ? '${snapshot.host.cpuModel} ($archCores)'
        : archCores;

    final entries = <(String, String)>[
      (l10n.systemStatusZdirVersion, versionText),
      (l10n.systemStatusUptime, _formatUptime(snapshot.uptimeSeconds, locale)),
      (l10n.systemStatusOs, snapshot.host.displayOs),
      (l10n.systemStatusCpuModel, cpuDisplay),
      if (snapshot.host.kernelVersion.isNotEmpty)
        (l10n.systemStatusKernel, snapshot.host.kernelVersion),
    ];

    return CloudAirCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 14, endIndent: 14, color: tokens.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 88,
                    child: Text(
                      entries[i].$1,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      entries[i].$2,
                      textAlign: TextAlign.end,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: tokens.inkSecondary,
        ),
      ),
    );
  }
}

class _ScopePill extends StatelessWidget {
  const _ScopePill({required this.label, required this.highlighted});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: highlighted ? tokens.brandSoft : tokens.surfaceVariant,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: highlighted ? tokens.brandText : tokens.inkSecondary,
        ),
      ),
    );
  }
}

class _MetricProgressBar extends StatelessWidget {
  const _MetricProgressBar({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: LinearProgressIndicator(
        value: ratio.clamp(0.0, 1.0),
        minHeight: 6,
        backgroundColor: tokens.surfaceVariant,
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }
}

class _DiskRow extends StatelessWidget {
  const _DiskRow({
    required this.disk,
    required this.barColor,
    required this.freeLabel,
  });

  final SystemDiskInfo disk;
  final Color barColor;
  final String freeLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(LucideIcons.hardDrive, size: 15, color: tokens.inkSecondary),
            const SizedBox(width: 7),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      disk.mountPoint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.ink,
                      ),
                    ),
                  ),
                  if (disk.fsType.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceVariant,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        disk.fsType,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${disk.usedPercent.toStringAsFixed(1)}%',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: barColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _MetricProgressBar(
          ratio: disk.usedPercent / 100.0,
          color: barColor,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              '${Formatters.fileSize(disk.used)} / ${Formatters.fileSize(disk.total)}',
              style: TextStyle(
                fontSize: 11.5,
                color: tokens.inkSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            Text(
              freeLabel,
              style: TextStyle(
                fontSize: 11.5,
                color: tokens.inkSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
