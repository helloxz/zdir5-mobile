// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Zdir5';

  @override
  String get navFiles => 'Files';

  @override
  String get navTransfers => 'Transfers';

  @override
  String get navShares => 'Shares';

  @override
  String get navTrash => 'Trash';

  @override
  String get navSettings => 'Settings';

  @override
  String get navAccount => 'Account';

  @override
  String get roleAdmin => 'Administrator';

  @override
  String get roleUser => 'User';

  @override
  String get loginTitle => 'Sign in to Zdir5';

  @override
  String get loginSubtitle => 'Connect to your self-hosted Zdir5 instance';

  @override
  String get serverSectionTitle => 'Zdir5 Server';

  @override
  String get serverSelectPrompt => 'Add or select a Zdir5 server';

  @override
  String get serverManageAction => 'Manage';

  @override
  String get serverAddTitle => 'Add Server';

  @override
  String get serverEditTitle => 'Edit Server';

  @override
  String get serverNameLabel => 'Display Name';

  @override
  String get serverNameHint => 'e.g. Home NAS';

  @override
  String get serverUrlLabel => 'Server Address';

  @override
  String get serverUrlHint =>
      'https://files.example.com or http://192.168.1.10:8060';

  @override
  String get serverUrlHelper =>
      'Supports both public HTTPS and LAN HTTP addresses';

  @override
  String get serverTestConnection => 'Test Connection';

  @override
  String get serverTesting => 'Testing...';

  @override
  String get serverTestSuccess => 'Server reachable and initialized';

  @override
  String get serverTestNotInitialized =>
      'Server is reachable, but initial admin setup has not been completed on the web UI yet';

  @override
  String get serverEmptyTitle => 'No servers yet';

  @override
  String get serverEmptySubtitle => 'Add your Zdir5 server URL to get started';

  @override
  String get serverDeleteTitle => 'Remove Server';

  @override
  String serverDeleteConfirm(String name) {
    return 'Remove \"$name\" and clear its saved session from this device?';
  }

  @override
  String get serverSwitchTitle => 'Switch Server';

  @override
  String get usernameLabel => 'Username';

  @override
  String get usernameHint => 'Enter your username';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordHint => 'Enter your password';

  @override
  String get captchaLabel => 'Verification Code';

  @override
  String get captchaHint => 'Enter 4-character code';

  @override
  String get captchaLoading => 'Loading...';

  @override
  String get captchaRefreshTooltip => 'Refresh verification code';

  @override
  String get captchaLoadFailed => 'Tap to retry';

  @override
  String get signInButton => 'Sign In';

  @override
  String get signingIn => 'Signing in...';

  @override
  String get twoFactorTitle => 'Two-Factor Verification';

  @override
  String get twoFactorSubtitle =>
      'Enter the 6-digit code from your authenticator app or a one-time recovery code.';

  @override
  String get twoFactorCodeLabel => 'Authenticator or Recovery Code';

  @override
  String get twoFactorCodeHint => '123456';

  @override
  String get twoFactorVerifyButton => 'Verify & Sign In';

  @override
  String get twoFactorVerifying => 'Verifying...';

  @override
  String get twoFactorBackToLogin => 'Back to Sign In';

  @override
  String get validationRequired => 'This field is required';

  @override
  String get validationUrlEmpty => 'Please enter a server address';

  @override
  String get validationUrlInvalid => 'Please enter a valid server URL';

  @override
  String get validationUrlScheme =>
      'Only http:// and https:// URLs are supported';

  @override
  String get validationSelectServer => 'Please add and select a server first';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get accountTitle => 'Account & Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeSystem => 'Follow System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'Follow System';

  @override
  String get languageZh => '简体中文';

  @override
  String get languageEn => 'English';

  @override
  String get settingsServers => 'Server Connections';

  @override
  String get settingsPrivacy => 'Privacy';

  @override
  String get settingsTelemetryTitle => 'Anonymous usage statistics';

  @override
  String get settingsTelemetrySubtitle =>
      'When enabled, reports app version, OS version, and a random install ID. No account, server, or file data is included.';

  @override
  String get settingsCurrentServer => 'Current Server';

  @override
  String get settingsSwitchServer => 'Switch';

  @override
  String get settingsAccountSection => 'Account';

  @override
  String get settingsWebDavHint =>
      'Personal WebDAV configuration will be available in M6.';

  @override
  String get signOutButton => 'Sign Out';

  @override
  String get signOutConfirmTitle => 'Sign Out';

  @override
  String signOutConfirmMessage(String server) {
    return 'Sign out of \"$server\"? Saved session credentials for this server will be cleared.';
  }

  @override
  String get cancelAction => 'Cancel';

  @override
  String get confirmAction => 'Confirm';

  @override
  String get saveAction => 'Save';

  @override
  String get deleteAction => 'Delete';

  @override
  String get retryAction => 'Retry';

  @override
  String milestonePlaceholderTitle(String feature) {
    return '$feature — Coming in Next Milestone';
  }

  @override
  String milestoneFilesDesc(String username, String role) {
    return 'Signed in successfully as $username ($role). File browsing, multi-storage switching, and preview arrive in M2–M4.';
  }

  @override
  String get milestoneTransfersDesc =>
      'Persistent chunked uploads and download queue backed by Drift SQLite arrive in M5.';

  @override
  String get milestoneSharesDesc =>
      'Administrator share link creation and management arrive in M6.';

  @override
  String get milestoneTrashDesc =>
      'Administrator trash recovery and cleanup arrive in M6.';

  @override
  String get sessionRestoring => 'Checking session...';

  @override
  String get sessionExpiredBanner =>
      'Your session has expired. Please sign in again.';

  @override
  String get networkError =>
      'Network error. Please check your connection and server address.';

  @override
  String get unknownError => 'Something went wrong. Please try again.';

  @override
  String get filesMySpace => 'My Files';

  @override
  String get filesRootLabel => 'Root';

  @override
  String get filesSearchHint => 'Search files and folders...';

  @override
  String filesItemCount(int count) {
    return '$count items';
  }

  @override
  String get filesEmptyFolderTitle => 'This folder is empty';

  @override
  String get filesEmptyFolderSubtitle => 'No files or directories here yet.';

  @override
  String get filesNoStorageTitle => 'No accessible storages';

  @override
  String get filesNoStorageSubtitle =>
      'Please check your storage configuration on the server.';

  @override
  String get filesLoadFailed => 'Unable to load files';

  @override
  String get filesSortTitle => 'Sort By';

  @override
  String get filesSortName => 'Name';

  @override
  String get filesSortSize => 'Size';

  @override
  String get filesSortModified => 'Modified Time';

  @override
  String get filesSortAsc => 'Ascending';

  @override
  String get filesSortDesc => 'Descending';

  @override
  String get filesViewListTooltip => 'Switch to list view';

  @override
  String get filesViewGridTooltip => 'Switch to grid view';

  @override
  String get filesUpLevel => 'Parent folder';

  @override
  String get filesStatusPublic => 'Public';

  @override
  String filesStatusShares(int count) {
    return '$count shares';
  }

  @override
  String get filesLoadingMore => 'Loading more...';

  @override
  String get filesSearchTitle => 'Search';

  @override
  String filesSearchSubmitHint(String storage) {
    return 'Type a keyword to search in $storage';
  }

  @override
  String get filesSearchHistoryTitle => 'Recent Searches';

  @override
  String get filesSearchHistoryClear => 'Clear';

  @override
  String get filesSearchNoResults => 'No matching files or folders';

  @override
  String get filesSearchNoResultsSubtitle =>
      'Try a different keyword or check spelling.';

  @override
  String get filesSearchTruncated =>
      'Showing top results. Narrow your query for more specific matches.';

  @override
  String get filesSearchIncomplete =>
      'Some directories were skipped due to server scan limits.';

  @override
  String filesSearchInFolder(String path) {
    return 'In $path';
  }

  @override
  String get filesDetailHeader => 'Details';

  @override
  String get filesDetailEmptyHint => 'Select a file or folder to view details';

  @override
  String get filesDetailTypeFolder => 'Folder';

  @override
  String get filesDetailTypeFile => 'File';

  @override
  String get filesDetailSize => 'Size';

  @override
  String get filesDetailModified => 'Modified';

  @override
  String get filesDetailPath => 'Path';

  @override
  String get filesDetailStatus => 'Visibility';

  @override
  String get filesDetailPrivate => 'Private';

  @override
  String get filesDetailOpenFolder => 'Open Folder';

  @override
  String get filesDetailNextMilestoneHint =>
      'Native preview and upload/download queue arrive in M4–M5.';

  @override
  String get filesCreateTitle => 'Create New';

  @override
  String get filesCreateFolder => 'New Folder';

  @override
  String get filesCreateFolderSubtitle => 'Create a subdirectory here';

  @override
  String get filesCreateFile => 'New Empty File';

  @override
  String get filesCreateFileSubtitle => 'Create a blank text or code file';

  @override
  String get filesCreateFolderHint => 'Folder name';

  @override
  String get filesCreateFileHint => 'e.g. notes.md';

  @override
  String get filesCreateAction => 'Create';

  @override
  String filesCreatedSuccess(String name) {
    return 'Created \"$name\"';
  }

  @override
  String get filesOperationCreating => 'Creating...';

  @override
  String get filesOperationRenaming => 'Renaming...';

  @override
  String get filesOperationDeleting => 'Deleting...';

  @override
  String get filesOperationPasting => 'Pasting...';

  @override
  String get filesInvalidName => 'Name cannot contain / or \\ or be . / ..';

  @override
  String get filesActionRename => 'Rename';

  @override
  String get filesActionCopy => 'Copy';

  @override
  String get filesActionMove => 'Move';

  @override
  String get filesActionDelete => 'Delete';

  @override
  String get filesActionExtract => 'Extract Here';

  @override
  String get filesActionCompress => 'Compress ZIP';

  @override
  String get filesActionDirectLink => 'Temporary Link';

  @override
  String get filesActionSelect => 'Select';

  @override
  String get filesRenameTitle => 'Rename';

  @override
  String filesRenamedSuccess(String name) {
    return 'Renamed to \"$name\"';
  }

  @override
  String get filesDeleteTitle => 'Delete';

  @override
  String filesDeleteSingleConfirm(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String filesDeleteBatchConfirm(int count) {
    return 'Delete $count selected items?';
  }

  @override
  String get filesDeleteTrashAdminNote =>
      'Deleted items will be moved to the Trash.';

  @override
  String get filesDeleteTrashUserNote =>
      'Deleted items can only be recovered by an administrator.';

  @override
  String get filesDeletePermanentNote =>
      'This storage does not support Trash. Deletion is permanent.';

  @override
  String get filesDeleteRecursiveNote =>
      'Selected folders and all files inside them will also be removed.';

  @override
  String get filesDeletedSuccess => 'Deleted successfully';

  @override
  String filesSelectionCount(int count) {
    return '$count selected';
  }

  @override
  String get filesSelectAll => 'All';

  @override
  String get filesDeselectAll => 'Clear';

  @override
  String filesClipboardCopied(int count) {
    return '$count copied · open destination';
  }

  @override
  String filesClipboardMoving(int count) {
    return '$count moving · open destination';
  }

  @override
  String get filesPasteHere => 'Paste';

  @override
  String filesPasteSuccess(int count) {
    return '$count item(s) pasted';
  }

  @override
  String get filesUnpublishConfirmTitle => 'Unpublish Directory?';

  @override
  String get filesUnpublishConfirmMessage =>
      'Moving a published top-level directory into a subfolder will automatically unpublish it from the public homepage. Continue?';

  @override
  String filesBatchResultSummary(int succeeded, int failed) {
    return '$succeeded succeeded, $failed failed';
  }

  @override
  String get filesDirectLinkTitle => 'Temporary Link';

  @override
  String filesDirectLinkExpires(String time) {
    return 'Expires at $time';
  }

  @override
  String get filesDirectLinkCopy => 'Copy Link';

  @override
  String get filesDirectLinkCopied => 'Temporary link copied to clipboard';

  @override
  String get filesCompressBatchTitle => 'Compress to ZIP';

  @override
  String get filesCompressBatchHint => 'Archive name (e.g. backup.zip)';

  @override
  String filesArchiveExtracting(String name) {
    return 'Extracting $name...';
  }

  @override
  String filesArchiveCompressing(String name) {
    return 'Compressing into $name...';
  }

  @override
  String filesArchiveCompleted(String target) {
    return 'Archive task completed: $target';
  }

  @override
  String get filesArchiveFailed => 'Archive task failed';

  @override
  String filesArchiveProcessed(String size) {
    return 'Processed $size';
  }

  @override
  String get previewOpenAction => 'Preview';

  @override
  String get previewOpenExternal => 'Open With';

  @override
  String get previewShareFile => 'Share';

  @override
  String get previewDownloading => 'Downloading...';

  @override
  String get previewPreparingOpen => 'Preparing file...';

  @override
  String get previewPreparingShare => 'Preparing to share...';

  @override
  String get previewLoadFailed => 'Unable to preview this file.';

  @override
  String get previewVideoUnsupportedCodec =>
      'This video can\'t be decoded. Its codec may not be supported.';

  @override
  String get previewVideoSlowLoading => 'Network is slow, still buffering...';

  @override
  String get previewVideoLoadTimeout =>
      'Video loading timed out. Check your network and try again.';

  @override
  String get previewContinueWaiting => 'Keep waiting';

  @override
  String get previewAudioUnavailable =>
      'Audio output unavailable or undecodable; playing muted';

  @override
  String get previewAudioTitle => 'Audio Player';

  @override
  String get previewAudioPlaylist => 'Playlist';

  @override
  String get previewAudioLoop => 'Repeat One';

  @override
  String get previewPlaybackSpeed => 'Playback speed';

  @override
  String get previewVolume => 'Volume';

  @override
  String get previewMute => 'Mute';

  @override
  String get previewUnmute => 'Unmute';

  @override
  String get previewVolumeUnavailable =>
      'Audio output is unavailable on this device, so volume cannot be adjusted.';

  @override
  String get previewOpenExternalFailed =>
      'Unable to open this image with another app';

  @override
  String get previewAudioLoopOn => 'Repeat One: On';

  @override
  String get previewAudioLoopOff => 'Sequential Play';

  @override
  String get previewAudioLoopEnabled => 'Repeat One enabled';

  @override
  String get previewAudioLoopDisabled => 'Switched to sequential play';

  @override
  String get previewMarkdownRendered => 'Rendered view';

  @override
  String get previewMarkdownSource => 'Source view';

  @override
  String get previewCopyText => 'Copy text';

  @override
  String get previewCopied => 'Copied to clipboard';

  @override
  String get previewEditAction => 'Edit';

  @override
  String get previewEditSaved => 'Saved successfully';

  @override
  String get previewTextTooLargeTitle => 'File exceeds 100 KiB limit';

  @override
  String get previewTextTooLargeSubtitle =>
      'Open this file with a system app to view or edit it.';

  @override
  String get previewImageTooLargeBySizeTitle =>
      'Image exceeds the 20 MiB preview limit';

  @override
  String previewImageTooLargeByDimensionsTitle(int width, int height) {
    return 'Image is too large to preview ($width × $height)';
  }

  @override
  String get previewImageTooLargeSubtitle =>
      'Preview is unavailable in the app. Return to the file list to open it with another app or share it.';

  @override
  String get vaultImageTooLargeSubtitle =>
      'This vault image cannot be previewed in the app.';

  @override
  String get previewEditTooLargeWarning =>
      'Content exceeds the 100 KiB edit limit. Trim text before saving.';

  @override
  String get previewConflictTitle => 'File Modified on Server';

  @override
  String get previewConflictMessage =>
      'This file was updated elsewhere since you opened it. Reload the latest version or force overwrite with your changes.';

  @override
  String get previewConflictReload => 'Reload Latest';

  @override
  String get previewConflictOverwrite => 'Force Overwrite';

  @override
  String get previewDiscardTitle => 'Discard Unsaved Changes?';

  @override
  String get previewDiscardMessage => 'Your edits have not been saved yet.';

  @override
  String get previewDiscardConfirm => 'Discard';

  @override
  String get filesCreateUploadFiles => 'Upload Files';

  @override
  String get filesCreateUploadFilesSubtitle =>
      'Pick one or more files from this device';

  @override
  String get filesCreateUploadMedia => 'Upload Photos & Videos';

  @override
  String get filesCreateUploadMediaSubtitle =>
      'Choose photos or videos from your library';

  @override
  String get filesActionDownload => 'Download';

  @override
  String get transfersTitle => 'Transfers';

  @override
  String transfersActiveCount(int count) {
    return '$count active';
  }

  @override
  String get transfersClearFinished => 'Clear Finished';

  @override
  String get transfersFilterAll => 'All';

  @override
  String get transfersFilterActive => 'Active';

  @override
  String get transfersFilterUploads => 'Uploads';

  @override
  String get transfersFilterDownloads => 'Downloads';

  @override
  String get transfersFilterCompleted => 'Completed';

  @override
  String get transfersEmptyTitle => 'No transfers yet';

  @override
  String get transfersEmptySubtitle =>
      'Upload files or download items from your storages to track progress and resume anytime.';

  @override
  String get transfersEmptyFilterTitle => 'No matching transfers';

  @override
  String get transfersModeSingle => 'Standard Upload';

  @override
  String transfersModeChunked(int done, int total) {
    return 'Chunks $done/$total';
  }

  @override
  String get transfersModeDirect => 'S3 Direct';

  @override
  String get transfersModeDownload => 'Download';

  @override
  String get transfersStatusQueued => 'Queued';

  @override
  String get transfersStatusRunning => 'Transferring';

  @override
  String get transfersStatusPaused => 'Paused';

  @override
  String get transfersStatusConflict => 'Name Conflict';

  @override
  String get transfersStatusCompleted => 'Completed';

  @override
  String get transfersStatusFailed => 'Failed';

  @override
  String get transfersStatusCancelled => 'Cancelled';

  @override
  String get transfersActionPause => 'Pause';

  @override
  String get transfersActionResume => 'Resume';

  @override
  String get transfersActionRetry => 'Retry';

  @override
  String get transfersActionOverwrite => 'Overwrite';

  @override
  String get transfersActionCancel => 'Cancel';

  @override
  String get transfersActionRemove => 'Remove';

  @override
  String get transfersActionOpen => 'Open';

  @override
  String get transfersActionShare => 'Share';

  @override
  String get filesOpenLocationAction => 'Open location';

  @override
  String get filesRevealStorageUnavailable =>
      'The storage is unavailable or has been removed, so the location could not be opened.';

  @override
  String get filesRevealDirectoryUnavailable =>
      'Could not open the target folder. Please try again.';

  @override
  String filesRevealNotFound(String name) {
    return 'Opened the folder, but \"$name\" was not found. It may have been moved, deleted, or beyond the automatic search range.';
  }

  @override
  String get transfersConflictHint =>
      'A file with this name already exists on the server. Overwrite it?';

  @override
  String transfersEnqueuedUploads(int count) {
    return 'Added $count upload(s) to queue';
  }

  @override
  String transfersEnqueuedDownloads(int count) {
    return 'Added $count download(s) to queue';
  }

  @override
  String get transfersViewQueue => 'View';

  @override
  String get transfersRemoveDialogTitle => 'Remove Transfer Record';

  @override
  String transfersRemoveDialogMessage(String name) {
    return 'Remove \"$name\" from the transfer list?';
  }

  @override
  String get transfersRemoveDeleteLocal => 'Also delete downloaded local file';

  @override
  String get transfersFileMissing =>
      'Downloaded file no longer exists on this device.';

  @override
  String transfersTargetFolder(String path) {
    return 'To /$path';
  }

  @override
  String get transfersTargetRoot => 'To /';

  @override
  String get transfersSavedLocally => 'Saved to device';

  @override
  String get sharesTitle => 'Shares';

  @override
  String sharesTotalSummary(int count) {
    return '$count share link(s)';
  }

  @override
  String get sharesFilterAll => 'All';

  @override
  String get sharesFilterActive => 'Active';

  @override
  String get sharesFilterExpired => 'Expired';

  @override
  String get sharesStatusActive => 'Active';

  @override
  String get sharesStatusExpired => 'Expired';

  @override
  String get sharesStatusMissing => 'Target Missing';

  @override
  String get sharesPasswordBadge => 'Password Protected';

  @override
  String get sharesCopyLink => 'Copy Link';

  @override
  String get sharesLinkCopied => 'Share link copied to clipboard';

  @override
  String get sharesCreateTitle => 'Create Share';

  @override
  String get sharesEditTitle => 'Edit Share';

  @override
  String get sharesCreateAction => 'Create Share';

  @override
  String get sharesCreatedTitle => 'Share Link Ready';

  @override
  String get sharesUpdatedSuccess => 'Share updated';

  @override
  String get sharesRemarkLabel => 'Remark (optional)';

  @override
  String get sharesRemarkHint => 'e.g. Project Handover';

  @override
  String get sharesDescriptionLabel => 'Description (optional)';

  @override
  String get sharesDescriptionHint => 'Supports Markdown notes';

  @override
  String get sharesPasswordProtect => 'Require Access Password';

  @override
  String get sharesPasswordLabel => 'Access Password';

  @override
  String get sharesPasswordHint => 'Enter share access password';

  @override
  String get sharesExpiryLabel => 'Expiration';

  @override
  String get sharesExpiryPermanent => 'Never Expires';

  @override
  String get sharesExpiry1Day => '1 Day';

  @override
  String get sharesExpiry7Days => '7 Days';

  @override
  String get sharesExpiry30Days => '30 Days';

  @override
  String get sharesExpiryCustom => 'Custom Date';

  @override
  String get sharesExpiryInvalid => 'Please select a future expiration date';

  @override
  String get sharesDeleteTitle => 'Delete Share';

  @override
  String sharesDeleteConfirm(String name) {
    return 'Delete share \"$name\"? Existing links will stop working immediately.';
  }

  @override
  String get sharesDeletedSuccess => 'Share deleted';

  @override
  String sharesCleanupAction(int count) {
    return 'Clean Expired ($count)';
  }

  @override
  String get sharesCleanupTitle => 'Clean Up Expired Shares';

  @override
  String sharesCleanupConfirm(int count) {
    return 'Remove all $count expired share records?';
  }

  @override
  String sharesCleanupSuccess(int count) {
    return 'Removed $count expired share(s)';
  }

  @override
  String get sharesEmptyTitle => 'No share links yet';

  @override
  String get sharesEmptySubtitle =>
      'Open any file or folder details in Files to create a share link.';

  @override
  String get sharesProNotice =>
      'Creating share links requires a Zdir Pro license configured on your server.';

  @override
  String get trashTitle => 'Trash';

  @override
  String trashTotalCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
    );
    return '$_temp0';
  }

  @override
  String get trashSelectAction => 'Select';

  @override
  String trashAutoPurgeInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Auto-purge in $days days',
      one: 'Auto-purge in 1 day',
    );
    return '$_temp0';
  }

  @override
  String get trashAutoPurgeSoon => 'Auto-purge soon';

  @override
  String get trashRestoreAction => 'Restore';

  @override
  String get trashPurgeAction => 'Delete Permanently';

  @override
  String get trashEmptyAction => 'Empty Trash';

  @override
  String trashRestoredSuccess(String path) {
    return 'Restored to /$path';
  }

  @override
  String get trashConflictTitle => 'Restore Name Conflict';

  @override
  String trashConflictMessage(String name) {
    return '\"$name\" already exists at the original path. Restore it with a new name instead?';
  }

  @override
  String get trashConflictRenameAction => 'Restore & Rename';

  @override
  String get trashPurgeTitle => 'Permanent Deletion';

  @override
  String trashPurgeSingleConfirm(String name) {
    return 'Permanently delete \"$name\"? This cannot be undone.';
  }

  @override
  String trashPurgeBatchConfirm(int count) {
    return 'Permanently delete $count selected item(s)? This cannot be undone.';
  }

  @override
  String get trashPurgedSuccess => 'Permanently deleted';

  @override
  String get trashEmptyDialogTitle => 'Empty Trash';

  @override
  String trashEmptyDialogMessage(int count) {
    return 'Permanently delete all $count item(s) in Trash? This cannot be undone.';
  }

  @override
  String trashEmptiedSuccess(int count) {
    return 'Trash emptied ($count deleted)';
  }

  @override
  String trashDeletedBy(String actor, String time) {
    return 'Deleted by $actor · $time';
  }

  @override
  String get trashEmptyTitle => 'Trash is empty';

  @override
  String trashEmptySubtitle(int days) {
    return 'Deleted items from local storages are kept here and auto-purged after $days days.';
  }

  @override
  String get webdavTitle => 'Personal WebDAV';

  @override
  String get webdavSubtitle =>
      'Connect WebDAV clients directly to your personal folder using a dedicated password.';

  @override
  String get webdavEndpointLabel => 'WebDAV Server URL';

  @override
  String get webdavPasswordLabel => 'WebDAV Password';

  @override
  String get webdavPasswordUnset => 'Not set yet';

  @override
  String get webdavEnableLabel => 'Enable WebDAV Access';

  @override
  String get webdavEnableHelp => 'Allow read/write access via /dav';

  @override
  String get webdavCustomPasswordLabel => 'Custom WebDAV Password (optional)';

  @override
  String get webdavCustomPasswordHint =>
      '8–128 characters; leave blank to keep current';

  @override
  String get webdavRegenerateButton => 'Regenerate';

  @override
  String get webdavSavedSuccess => 'WebDAV settings saved';

  @override
  String get webdavRegeneratedSuccess => 'New WebDAV password generated';

  @override
  String get webdavCopiedEndpoint => 'WebDAV URL copied';

  @override
  String get webdavCopiedUsername => 'Username copied';

  @override
  String get webdavCopiedPassword => 'WebDAV password copied';

  @override
  String get settingsChangePasswordTitle => 'Change Password';

  @override
  String get settingsChangePasswordSubtitle =>
      'Other active sessions for this account will be signed out after updating.';

  @override
  String get settingsCurrentPassword => 'Current Password';

  @override
  String get settingsNewPassword => 'New Password';

  @override
  String get settingsConfirmPassword => 'Confirm New Password';

  @override
  String get settingsPasswordLengthRule => 'Password must be 8–128 characters';

  @override
  String get settingsPasswordMismatch => 'Passwords do not match';

  @override
  String get settingsPasswordChanged => 'Password updated successfully';

  @override
  String get settingsLocalCache => 'Local Cache';

  @override
  String get settingsClearingCache => 'Clearing...';

  @override
  String get settingsClearCacheTitle => 'Clear Local Cache';

  @override
  String get settingsClearCacheConfirm =>
      'Clear cached image thumbnails and temporary preview files? Downloaded files in Transfers will not be affected.';

  @override
  String get settingsCacheCleared => 'Local cache cleared';

  @override
  String get filesSwitchStorageTitle => 'Switch Storage';

  @override
  String get filesStorageTypeLocal => 'Local Storage';

  @override
  String get filesStorageTypeS3 => 'S3 Object Storage';

  @override
  String get filesStorageTypeWebdav => 'WebDAV';

  @override
  String get filesStorageTypeSftp => 'SFTP';

  @override
  String get filesStorageType115 => '115 Cloud';

  @override
  String get filesMoreActionsTooltip => 'More actions';

  @override
  String get navOfflineDownloads => 'Offline';

  @override
  String get navVault => 'Vault';

  @override
  String get navManage => 'More';

  @override
  String get navSystemStatus => 'System Status';

  @override
  String get navGroupPrimary => 'Workspace';

  @override
  String get navGroupManage => 'More';

  @override
  String get proFeatureUnavailableMessage =>
      'This feature is not currently enabled on this Zdir5 server and requires a matching server license.';

  @override
  String get proFeatureRefreshStatus => 'Refresh Status';

  @override
  String get vaultProNoticeTitle => 'Encrypted Vault Unavailable';

  @override
  String get vaultComingSoonTitle => 'Encrypted Vault Coming Next';

  @override
  String get vaultComingSoonSubtitle =>
      'Phase 2 Stage 2 will add encrypted browsing, Face ID / biometric lock, and background privacy blur.';

  @override
  String get manageHubSubtitle => 'Access shares, trash, and server status';

  @override
  String get manageSectionResources => 'Distribution & Cleanup';

  @override
  String get manageSectionServer => 'Server';

  @override
  String get manageSharesSubtitle =>
      'Manage share links, passcodes, and expiration';

  @override
  String get manageTrashSubtitle =>
      'Restore deleted items or purge to free disk space';

  @override
  String get manageSystemStatusSubtitle =>
      'Monitor CPU, memory, disks, and services';

  @override
  String manageCountItems(int count) {
    return '$count items';
  }

  @override
  String get transfersLocalSegment => 'Local';

  @override
  String get offlineProNoticeTitle => 'Offline Downloads Unavailable';

  @override
  String offlineActiveCount(int count) {
    return '$count offline download(s) active';
  }

  @override
  String get offlineEngineChecking => 'Checking engine status...';

  @override
  String offlineEngineRunningQuota(int count, int max) {
    return 'Running · $count/$max tasks';
  }

  @override
  String offlineEngineStoppedQuota(int count, int max) {
    return 'Stopped · $count/$max tasks';
  }

  @override
  String get offlineEngineNotInstalled =>
      'aria2-next engine is not installed on server';

  @override
  String get offlineEngineStartAction => 'Start Engine';

  @override
  String get offlineEngineStopAction => 'Stop Engine';

  @override
  String get offlineEngineStarted => 'Offline download engine started';

  @override
  String get offlineEngineStopped => 'Offline download engine stopped';

  @override
  String get offlineNewTaskAction => 'New Offline Download';

  @override
  String get offlinePasteAction => 'Paste';

  @override
  String get offlineFilterAll => 'All';

  @override
  String get offlineFilterActive => 'Active';

  @override
  String get offlineFilterCompleted => 'Completed';

  @override
  String get offlineFilterFailed => 'Failed';

  @override
  String get offlineEmptyTitle => 'No Offline Downloads';

  @override
  String get offlineEmptySubtitle =>
      'Add HTTP/HTTPS URLs, magnet links, or .torrent files to download directly onto your server.';

  @override
  String get offlineFilterEmptyTitle => 'No matching offline tasks';

  @override
  String get offlineStatusPending => 'Pending';

  @override
  String get offlineStatusActive => 'Downloading';

  @override
  String get offlineStatusWaiting => 'Waiting';

  @override
  String get offlineStatusPaused => 'Paused';

  @override
  String get offlineStatusCompleted => 'Completed';

  @override
  String get offlineStatusFailed => 'Failed';

  @override
  String get offlineStatusUnknown => 'Unknown';

  @override
  String offlineSavedTarget(String path) {
    return 'Save to /$path';
  }

  @override
  String get offlineCopyLinkAction => 'Copy URL';

  @override
  String get offlineSourceCopied => 'Download URL copied';

  @override
  String get offlineDeleteTitle => 'Delete Offline Task';

  @override
  String offlineDeleteConfirm(String name) {
    return 'Delete offline task \"$name\"?';
  }

  @override
  String get offlineDeleteFilesOption =>
      'Also delete downloaded files on server disk';

  @override
  String get offlineTaskDeleted => 'Offline task deleted';

  @override
  String get offlineTaskCreated => 'Offline download task created';

  @override
  String get offlineCreateTitle => 'New Offline Download';

  @override
  String get offlineCreateConfirm => 'Start Download';

  @override
  String get offlineSourceModeUri => 'URL / Magnet';

  @override
  String get offlineSourceModeTorrent => 'Torrent File';

  @override
  String get offlineSourceUrlLabel => 'Download URL or Magnet Link';

  @override
  String get offlineSourceUrlHint => 'https://... or magnet:?xt=urn:btih:...';

  @override
  String get offlinePickTorrentAction => 'Select .torrent File';

  @override
  String get offlineTorrentLimitHint => 'Single .torrent file up to 512 KiB';

  @override
  String get offlineTorrentTooLarge =>
      'Invalid torrent file or exceeds 512 KiB limit';

  @override
  String get offlineTorrentRequired => 'Please pick a .torrent file first';

  @override
  String get offlineSourceRequired =>
      'Please enter a download URL or magnet link';

  @override
  String get offlineTargetStorageLabel => 'Local Storage';

  @override
  String get offlineNoLocalStorage =>
      'No enabled local storage found. Offline downloads require a local storage.';

  @override
  String get offlineNoLocalStorageShort => 'No storage';

  @override
  String get offlineTargetDirLabel => 'Save Folder';

  @override
  String get offlineTargetRootOption => 'Storage root / (whole storage)';

  @override
  String get offlineRootUnsupported =>
      'This server version does not support saving to the storage root. Upgrade Zdir5 or choose a top-level folder.';

  @override
  String get offlineNoTargetDir =>
      'Invalid save folder. Choose a top-level folder or the storage root.';

  @override
  String get offlineNoTargetDirShort => 'No folders';

  @override
  String get settingsBiometricLockTitle => 'Biometric App Lock';

  @override
  String get biometricModeOff => 'Off';

  @override
  String get biometricModeVaultOnly => 'Vault Only';

  @override
  String get biometricModeAppWide => 'Entire App';

  @override
  String get biometricPromptApp => 'Authenticate to unlock Zdir5';

  @override
  String get biometricPromptVault => 'Authenticate to access Encrypted Vault';

  @override
  String get biometricPromptSettings => 'Authenticate to update lock settings';

  @override
  String get biometricAppLockedTitle => 'Zdir5 is Locked';

  @override
  String get biometricAppLockedSubtitle =>
      'Verify with Face ID, fingerprint, or device passcode to continue.';

  @override
  String get biometricUnlockButton => 'Unlock';

  @override
  String get biometricUnavailableOrCancelled =>
      'Authentication cancelled or unsupported on this device';

  @override
  String get settingsBiometricUpdated => 'Biometric lock settings updated';

  @override
  String get biometricNativeTitle => 'Authentication required';

  @override
  String get biometricNativeHint => 'Verify identity';

  @override
  String get biometricNativeCancel => 'Cancel';

  @override
  String get biometricNativeNotRecognized => 'Not recognized. Try again.';

  @override
  String get biometricNativeSuccess => 'Success';

  @override
  String get biometricNativeBiometricRequired => 'Biometric required';

  @override
  String get biometricNativeDeviceCredentialsRequired =>
      'Device credentials required';

  @override
  String get biometricNativeDeviceCredentialsSetupDescription =>
      'Set up a screen lock first';

  @override
  String get biometricNativeGoToSettings => 'Go to settings';

  @override
  String get biometricNativeGoToSettingsDescription =>
      'Biometric authentication is not set up on your device. Go to \'Settings > Security\' to add biometric authentication.';

  @override
  String get biometricNativeLockOut =>
      'Biometric authentication is disabled. Please lock and unlock your screen to enable it.';

  @override
  String get biometricNativeIosGoToSettingsDescription =>
      'Biometric authentication is not set up on your device. Please either enable Touch ID or Face ID on your phone.';

  @override
  String get biometricNativeFallbackTitle => 'Use Passcode';

  @override
  String get biometricNativeOkButton => 'OK';

  @override
  String get vaultBiometricGateTitle => 'Vault Access Protected';

  @override
  String get vaultBiometricGateSubtitle =>
      'Verify your identity with biometrics to open Encrypted Vault.';

  @override
  String get vaultInitTitle => 'Initialize Encrypted Vault';

  @override
  String get vaultInitSubtitle =>
      'Set a dedicated master password (6–128 chars). Keep it safe — lost passwords cannot be recovered.';

  @override
  String get vaultInitAction => 'Initialize & Unlock';

  @override
  String get vaultLockedTitle => 'Encrypted Vault Locked';

  @override
  String get vaultLockedSubtitle =>
      'Enter your vault password to unlock. Auto-locks after 30 minutes of inactivity and wipes local temp cache.';

  @override
  String get vaultLockedReadOnlySubtitle =>
      'This server is currently in read-only mode. Unlock to browse and download existing encrypted files.';

  @override
  String get vaultPasswordLabel => 'Vault Password';

  @override
  String get vaultPasswordHint => '6–128 characters';

  @override
  String get vaultPasswordLengthRule =>
      'Vault password must be 6–128 characters';

  @override
  String get vaultUnlockAction => 'Unlock Vault';

  @override
  String get vaultBiometricUnlockAction => 'Unlock with Face ID / Fingerprint';

  @override
  String get vaultOrUsePassword => 'or use password';

  @override
  String get vaultEnableBiometricUnlock =>
      'Securely store password for biometric quick unlock';

  @override
  String get vaultReadOnlyBanner =>
      'Read-only mode: browsing, preview, and download remain available.';

  @override
  String get vaultSearchHint => 'Search encrypted files or folders...';

  @override
  String get vaultEmptyDirTitle => 'This Folder is Empty';

  @override
  String get vaultEmptyDirSubtitle =>
      'Uploaded files are encrypted automatically. Local preview caches are wiped on lock.';

  @override
  String get vaultUploadEncryptedHint =>
      'Encrypted streaming upload (5 MiB chunks for large files)';

  @override
  String vaultUploadSuccess(String name) {
    return 'Encrypted upload complete: $name';
  }

  @override
  String get vaultUploadQueueTitle => 'Upload Queue';

  @override
  String get vaultUploadQueueEmpty => 'No upload tasks';

  @override
  String vaultUploadSummaryUploading(int current, int total) {
    return 'Encrypting upload $current/$total';
  }

  @override
  String vaultUploadSummaryDone(int succeeded, int total) {
    return 'Encrypted uploads $succeeded/$total';
  }

  @override
  String vaultUploadPendingCount(int count) {
    return '$count pending';
  }

  @override
  String get vaultUploadViewQueue => 'View queue';

  @override
  String get vaultUploadStatusUploading => 'Uploading';

  @override
  String get vaultUploadActionSkip => 'Skip';

  @override
  String get vaultUploadActionCancelAll => 'Cancel All';

  @override
  String get vaultPreparingPreview => 'Decrypting for preview...';

  @override
  String get vaultDeleteTitle => 'Permanently Delete';

  @override
  String vaultDeleteConfirm(String name) {
    return 'Permanently delete \"$name\"? Vault files bypass Trash and cannot be recovered.';
  }

  @override
  String vaultDeleteBatchConfirm(int count) {
    return 'Permanently delete $count selected item(s)? Vault files bypass Trash and cannot be recovered.';
  }

  @override
  String get vaultChangePasswordTitle => 'Change Vault Password';

  @override
  String get vaultChangePasswordSubtitle =>
      'Re-wraps the master key without re-encrypting files; other vault sessions will expire.';

  @override
  String get vaultPasswordChangedSuccess => 'Vault password updated';

  @override
  String get vaultClearBiometricTitle => 'Disable Biometric Quick Unlock';

  @override
  String get vaultClearBiometricSubtitle =>
      'Remove saved vault password from device Keychain/Keystore';

  @override
  String get vaultBiometricCleared => 'Saved vault password removed';

  @override
  String get vaultLockNowAction => 'Lock Now';

  @override
  String get vaultLockNowSubtitle =>
      'Destroy vault session and immediately wipe decrypted local cache';

  @override
  String get vaultLockedSuccess => 'Vault locked and decrypted cache cleared';

  @override
  String get systemStatusAutoRefreshOn => 'Auto-refresh every 5s';

  @override
  String get systemStatusAutoRefreshPaused => 'Auto-refresh paused';

  @override
  String systemStatusUpdatedAt(String time) {
    return 'Updated $time';
  }

  @override
  String get systemStatusOverviewSection => 'Server & Host';

  @override
  String get systemStatusZdirVersion => 'Zdir Version';

  @override
  String get systemStatusUptime => 'Uptime';

  @override
  String get systemStatusOs => 'Operating System';

  @override
  String systemStatusArchCores(String arch, int cores) {
    return '$arch · $cores cores';
  }

  @override
  String get systemStatusKernel => 'Kernel';

  @override
  String get systemStatusCpuModel => 'Processor';

  @override
  String get systemStatusResourcesSection => 'Live Resources';

  @override
  String get systemStatusCpu => 'CPU Usage';

  @override
  String get systemStatusMemory => 'Memory';

  @override
  String get systemStatusLoad => 'Load Average';

  @override
  String get systemStatusLoadHint => '1 / 5 / 15 min';

  @override
  String get systemStatusScopeHost => 'Host';

  @override
  String get systemStatusScopeContainer => 'Container';

  @override
  String systemStatusCpuLimitCores(String limit) {
    return 'Limit $limit cores';
  }

  @override
  String systemStatusMemoryAvailable(String size) {
    return '$size available';
  }

  @override
  String get systemStatusDisksSection => 'Disk Storage';

  @override
  String systemStatusDiskFree(String size) {
    return '$size free';
  }

  @override
  String get systemStatusDisksEmpty => 'No mounted disk metrics available';

  @override
  String get systemStatusProcessSection => 'Process & Services';

  @override
  String get systemStatusZdirProcess => 'Zdir Server';

  @override
  String systemStatusProcessMeta(String heap, int goroutines) {
    return 'Heap $heap · $goroutines goroutines';
  }

  @override
  String get systemStatusServiceDownloads => 'Offline Downloads (aria2-next)';

  @override
  String get systemStatusServiceTransfers => 'Cross-Cloud Transfer (rclone)';

  @override
  String get systemStatusServiceTunnel => 'Tunnel (cloudflared)';

  @override
  String get systemStatusStateRunning => 'Running';

  @override
  String get systemStatusStateIdle => 'Idle';

  @override
  String get systemStatusStateStopped => 'Stopped';

  @override
  String get systemStatusStateNotInstalled => 'Not installed';

  @override
  String get systemStatusStateUnavailable => 'Unavailable';

  @override
  String get systemStatusUnavailable => 'Not available on this host';

  @override
  String get shareInboxTitle => 'Send to Zdir5';

  @override
  String shareInboxFileSummary(int count, String size) {
    return '$count file(s) · $size';
  }

  @override
  String get shareInboxTargetStorage => 'Files';

  @override
  String get shareInboxTargetVault => 'Encrypted Vault';

  @override
  String get shareInboxStorageLabel => 'Storage';

  @override
  String get shareInboxFolderLabel => 'Folder';

  @override
  String get shareInboxRootFolder => 'Root (/)';

  @override
  String get shareInboxNoEligibleStorage =>
      'No enabled uploadable Local or S3 storage is available.';

  @override
  String get shareInboxVaultUnavailable =>
      'Encrypted Vault is unavailable or not initialized on this server.';

  @override
  String get shareInboxVaultReadOnly =>
      'Vault is currently in read-only mode and cannot accept uploads.';

  @override
  String get shareInboxVaultLockedHint =>
      'Vault is locked. Unlock to encrypt and upload.';

  @override
  String get shareInboxUploadAction => 'Upload';

  @override
  String get shareInboxVaultUploadAction => 'Encrypt & Upload';

  @override
  String shareInboxQueuedSuccess(int count) {
    return 'Queued $count file(s) for upload';
  }

  @override
  String shareInboxVaultUploading(int current, int total) {
    return 'Encrypting & uploading ($current/$total)...';
  }

  @override
  String shareInboxVaultUploadDone(int count) {
    return 'Encrypted & uploaded $count file(s) to Vault';
  }

  @override
  String shareInboxVaultUploadPartial(int succeeded, int failed) {
    return 'Uploaded $succeeded, $failed failed';
  }

  @override
  String get shareInboxSignInRequired =>
      'Sign in to Zdir5 before uploading shared files';

  @override
  String get settingsAboutSection => 'About';

  @override
  String get settingsCheckUpdateTitle => 'Check for Updates';

  @override
  String get settingsCheckingUpdate => 'Checking...';

  @override
  String get updateAvailableTitle => 'Update Available';

  @override
  String updateCurrentToLatest(String current, String latest) {
    return 'v$current → v$latest';
  }

  @override
  String get updateNoNotesFallback =>
      'A new version is available. Open your browser to download the latest APK.';

  @override
  String get updateDownloadAction => 'Download';

  @override
  String get updateLaterAction => 'Later';

  @override
  String get updateSkipVersionAction => 'Skip This Version';

  @override
  String updateAlreadyLatest(String version) {
    return 'You are on the latest version (v$version)';
  }

  @override
  String get updateCheckFailed =>
      'Failed to check for updates. Please try again later.';

  @override
  String get updateOpenBrowserFailed =>
      'Unable to open browser. Please visit the download page manually.';
}
