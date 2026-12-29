import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Zdir5'**
  String get appTitle;

  /// No description provided for @navFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get navFiles;

  /// No description provided for @navTransfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get navTransfers;

  /// No description provided for @navShares.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get navShares;

  /// No description provided for @navTrash.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get navTrash;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get navAccount;

  /// No description provided for @roleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get roleAdmin;

  /// No description provided for @roleUser.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get roleUser;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Zdir5'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to your self-hosted Zdir5 instance'**
  String get loginSubtitle;

  /// No description provided for @serverSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Zdir5 Server'**
  String get serverSectionTitle;

  /// No description provided for @serverSelectPrompt.
  ///
  /// In en, this message translates to:
  /// **'Add or select a Zdir5 server'**
  String get serverSelectPrompt;

  /// No description provided for @serverManageAction.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get serverManageAction;

  /// No description provided for @serverAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Server'**
  String get serverAddTitle;

  /// No description provided for @serverEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Server'**
  String get serverEditTitle;

  /// No description provided for @serverNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Display Name'**
  String get serverNameLabel;

  /// No description provided for @serverNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Home NAS'**
  String get serverNameHint;

  /// No description provided for @serverUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Server Address'**
  String get serverUrlLabel;

  /// No description provided for @serverUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://files.example.com or http://192.168.1.10:8060'**
  String get serverUrlHint;

  /// No description provided for @serverUrlHelper.
  ///
  /// In en, this message translates to:
  /// **'Supports both public HTTPS and LAN HTTP addresses'**
  String get serverUrlHelper;

  /// No description provided for @serverTestConnection.
  ///
  /// In en, this message translates to:
  /// **'Test Connection'**
  String get serverTestConnection;

  /// No description provided for @serverTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing...'**
  String get serverTesting;

  /// No description provided for @serverTestSuccess.
  ///
  /// In en, this message translates to:
  /// **'Server reachable and initialized'**
  String get serverTestSuccess;

  /// No description provided for @serverTestNotInitialized.
  ///
  /// In en, this message translates to:
  /// **'Server is reachable, but initial admin setup has not been completed on the web UI yet'**
  String get serverTestNotInitialized;

  /// No description provided for @serverEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No servers yet'**
  String get serverEmptyTitle;

  /// No description provided for @serverEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add your Zdir5 server URL to get started'**
  String get serverEmptySubtitle;

  /// No description provided for @serverDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Server'**
  String get serverDeleteTitle;

  /// No description provided for @serverDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" and clear its saved session from this device?'**
  String serverDeleteConfirm(String name);

  /// No description provided for @serverSwitchTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch Server'**
  String get serverSwitchTitle;

  /// No description provided for @usernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernameLabel;

  /// No description provided for @usernameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your username'**
  String get usernameHint;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get passwordHint;

  /// No description provided for @captchaLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification Code'**
  String get captchaLabel;

  /// No description provided for @captchaHint.
  ///
  /// In en, this message translates to:
  /// **'Enter 4-character code'**
  String get captchaHint;

  /// No description provided for @captchaLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get captchaLoading;

  /// No description provided for @captchaRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh verification code'**
  String get captchaRefreshTooltip;

  /// No description provided for @captchaLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Tap to retry'**
  String get captchaLoadFailed;

  /// No description provided for @signInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInButton;

  /// No description provided for @signingIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in...'**
  String get signingIn;

  /// No description provided for @twoFactorTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-Factor Verification'**
  String get twoFactorTitle;

  /// No description provided for @twoFactorSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app or a one-time recovery code.'**
  String get twoFactorSubtitle;

  /// No description provided for @twoFactorCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Authenticator or Recovery Code'**
  String get twoFactorCodeLabel;

  /// No description provided for @twoFactorCodeHint.
  ///
  /// In en, this message translates to:
  /// **'123456'**
  String get twoFactorCodeHint;

  /// No description provided for @twoFactorVerifyButton.
  ///
  /// In en, this message translates to:
  /// **'Verify & Sign In'**
  String get twoFactorVerifyButton;

  /// No description provided for @twoFactorVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying...'**
  String get twoFactorVerifying;

  /// No description provided for @twoFactorBackToLogin.
  ///
  /// In en, this message translates to:
  /// **'Back to Sign In'**
  String get twoFactorBackToLogin;

  /// No description provided for @validationRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get validationRequired;

  /// No description provided for @validationUrlEmpty.
  ///
  /// In en, this message translates to:
  /// **'Please enter a server address'**
  String get validationUrlEmpty;

  /// No description provided for @validationUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid server URL'**
  String get validationUrlInvalid;

  /// No description provided for @validationUrlScheme.
  ///
  /// In en, this message translates to:
  /// **'Only http:// and https:// URLs are supported'**
  String get validationUrlScheme;

  /// No description provided for @validationSelectServer.
  ///
  /// In en, this message translates to:
  /// **'Please add and select a server first'**
  String get validationSelectServer;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @accountTitle.
  ///
  /// In en, this message translates to:
  /// **'Account & Settings'**
  String get accountTitle;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow System'**
  String get languageSystem;

  /// No description provided for @languageZh.
  ///
  /// In en, this message translates to:
  /// **'简体中文'**
  String get languageZh;

  /// No description provided for @languageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @settingsServers.
  ///
  /// In en, this message translates to:
  /// **'Server Connections'**
  String get settingsServers;

  /// No description provided for @settingsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get settingsPrivacy;

  /// No description provided for @settingsTelemetryTitle.
  ///
  /// In en, this message translates to:
  /// **'Anonymous usage statistics'**
  String get settingsTelemetryTitle;

  /// No description provided for @settingsTelemetrySubtitle.
  ///
  /// In en, this message translates to:
  /// **'When enabled, reports app version, OS version, and a random install ID. No account, server, or file data is included.'**
  String get settingsTelemetrySubtitle;

  /// No description provided for @settingsCurrentServer.
  ///
  /// In en, this message translates to:
  /// **'Current Server'**
  String get settingsCurrentServer;

  /// No description provided for @settingsSwitchServer.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get settingsSwitchServer;

  /// No description provided for @settingsAccountSection.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsAccountSection;

  /// No description provided for @settingsWebDavHint.
  ///
  /// In en, this message translates to:
  /// **'Personal WebDAV configuration will be available in M6.'**
  String get settingsWebDavHint;

  /// No description provided for @signOutButton.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOutButton;

  /// No description provided for @signOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOutConfirmTitle;

  /// No description provided for @signOutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Sign out of \"{server}\"? Saved session credentials for this server will be cleared.'**
  String signOutConfirmMessage(String server);

  /// No description provided for @cancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelAction;

  /// No description provided for @confirmAction.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirmAction;

  /// No description provided for @saveAction.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveAction;

  /// No description provided for @deleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteAction;

  /// No description provided for @retryAction.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retryAction;

  /// No description provided for @milestonePlaceholderTitle.
  ///
  /// In en, this message translates to:
  /// **'{feature} — Coming in Next Milestone'**
  String milestonePlaceholderTitle(String feature);

  /// No description provided for @milestoneFilesDesc.
  ///
  /// In en, this message translates to:
  /// **'Signed in successfully as {username} ({role}). File browsing, multi-storage switching, and preview arrive in M2–M4.'**
  String milestoneFilesDesc(String username, String role);

  /// No description provided for @milestoneTransfersDesc.
  ///
  /// In en, this message translates to:
  /// **'Persistent chunked uploads and download queue backed by Drift SQLite arrive in M5.'**
  String get milestoneTransfersDesc;

  /// No description provided for @milestoneSharesDesc.
  ///
  /// In en, this message translates to:
  /// **'Administrator share link creation and management arrive in M6.'**
  String get milestoneSharesDesc;

  /// No description provided for @milestoneTrashDesc.
  ///
  /// In en, this message translates to:
  /// **'Administrator trash recovery and cleanup arrive in M6.'**
  String get milestoneTrashDesc;

  /// No description provided for @sessionRestoring.
  ///
  /// In en, this message translates to:
  /// **'Checking session...'**
  String get sessionRestoring;

  /// No description provided for @sessionExpiredBanner.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please sign in again.'**
  String get sessionExpiredBanner;

  /// No description provided for @networkError.
  ///
  /// In en, this message translates to:
  /// **'Network error. Please check your connection and server address.'**
  String get networkError;

  /// No description provided for @unknownError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get unknownError;

  /// No description provided for @filesMySpace.
  ///
  /// In en, this message translates to:
  /// **'My Files'**
  String get filesMySpace;

  /// No description provided for @filesRootLabel.
  ///
  /// In en, this message translates to:
  /// **'Root'**
  String get filesRootLabel;

  /// No description provided for @filesSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search files and folders...'**
  String get filesSearchHint;

  /// No description provided for @filesItemCount.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String filesItemCount(int count);

  /// No description provided for @filesEmptyFolderTitle.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get filesEmptyFolderTitle;

  /// No description provided for @filesEmptyFolderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'No files or directories here yet.'**
  String get filesEmptyFolderSubtitle;

  /// No description provided for @filesNoStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'No accessible storages'**
  String get filesNoStorageTitle;

  /// No description provided for @filesNoStorageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Please check your storage configuration on the server.'**
  String get filesNoStorageSubtitle;

  /// No description provided for @filesLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to load files'**
  String get filesLoadFailed;

  /// No description provided for @filesSortTitle.
  ///
  /// In en, this message translates to:
  /// **'Sort By'**
  String get filesSortTitle;

  /// No description provided for @filesSortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get filesSortName;

  /// No description provided for @filesSortSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get filesSortSize;

  /// No description provided for @filesSortModified.
  ///
  /// In en, this message translates to:
  /// **'Modified Time'**
  String get filesSortModified;

  /// No description provided for @filesSortAsc.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get filesSortAsc;

  /// No description provided for @filesSortDesc.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get filesSortDesc;

  /// No description provided for @filesViewListTooltip.
  ///
  /// In en, this message translates to:
  /// **'Switch to list view'**
  String get filesViewListTooltip;

  /// No description provided for @filesViewGridTooltip.
  ///
  /// In en, this message translates to:
  /// **'Switch to grid view'**
  String get filesViewGridTooltip;

  /// No description provided for @filesUpLevel.
  ///
  /// In en, this message translates to:
  /// **'Parent folder'**
  String get filesUpLevel;

  /// No description provided for @filesStatusPublic.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get filesStatusPublic;

  /// No description provided for @filesStatusShares.
  ///
  /// In en, this message translates to:
  /// **'{count} shares'**
  String filesStatusShares(int count);

  /// No description provided for @filesLoadingMore.
  ///
  /// In en, this message translates to:
  /// **'Loading more...'**
  String get filesLoadingMore;

  /// No description provided for @filesSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get filesSearchTitle;

  /// No description provided for @filesSearchSubmitHint.
  ///
  /// In en, this message translates to:
  /// **'Type a keyword to search in {storage}'**
  String filesSearchSubmitHint(String storage);

  /// No description provided for @filesSearchHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent Searches'**
  String get filesSearchHistoryTitle;

  /// No description provided for @filesSearchHistoryClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get filesSearchHistoryClear;

  /// No description provided for @filesSearchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching files or folders'**
  String get filesSearchNoResults;

  /// No description provided for @filesSearchNoResultsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Try a different keyword or check spelling.'**
  String get filesSearchNoResultsSubtitle;

  /// No description provided for @filesSearchTruncated.
  ///
  /// In en, this message translates to:
  /// **'Showing top results. Narrow your query for more specific matches.'**
  String get filesSearchTruncated;

  /// No description provided for @filesSearchIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Some directories were skipped due to server scan limits.'**
  String get filesSearchIncomplete;

  /// No description provided for @filesSearchInFolder.
  ///
  /// In en, this message translates to:
  /// **'In {path}'**
  String filesSearchInFolder(String path);

  /// No description provided for @filesDetailHeader.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get filesDetailHeader;

  /// No description provided for @filesDetailEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Select a file or folder to view details'**
  String get filesDetailEmptyHint;

  /// No description provided for @filesDetailTypeFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get filesDetailTypeFolder;

  /// No description provided for @filesDetailTypeFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get filesDetailTypeFile;

  /// No description provided for @filesDetailSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get filesDetailSize;

  /// No description provided for @filesDetailModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get filesDetailModified;

  /// No description provided for @filesDetailPath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get filesDetailPath;

  /// No description provided for @filesDetailStatus.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get filesDetailStatus;

  /// No description provided for @filesDetailPrivate.
  ///
  /// In en, this message translates to:
  /// **'Private'**
  String get filesDetailPrivate;

  /// No description provided for @filesDetailOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open Folder'**
  String get filesDetailOpenFolder;

  /// No description provided for @filesDetailNextMilestoneHint.
  ///
  /// In en, this message translates to:
  /// **'Native preview and upload/download queue arrive in M4–M5.'**
  String get filesDetailNextMilestoneHint;

  /// No description provided for @filesCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create New'**
  String get filesCreateTitle;

  /// No description provided for @filesCreateFolder.
  ///
  /// In en, this message translates to:
  /// **'New Folder'**
  String get filesCreateFolder;

  /// No description provided for @filesCreateFolderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create a subdirectory here'**
  String get filesCreateFolderSubtitle;

  /// No description provided for @filesCreateFile.
  ///
  /// In en, this message translates to:
  /// **'New Empty File'**
  String get filesCreateFile;

  /// No description provided for @filesCreateFileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create a blank text or code file'**
  String get filesCreateFileSubtitle;

  /// No description provided for @filesCreateFolderHint.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get filesCreateFolderHint;

  /// No description provided for @filesCreateFileHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. notes.md'**
  String get filesCreateFileHint;

  /// No description provided for @filesCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get filesCreateAction;

  /// No description provided for @filesCreatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Created \"{name}\"'**
  String filesCreatedSuccess(String name);

  /// No description provided for @filesOperationCreating.
  ///
  /// In en, this message translates to:
  /// **'Creating...'**
  String get filesOperationCreating;

  /// No description provided for @filesOperationRenaming.
  ///
  /// In en, this message translates to:
  /// **'Renaming...'**
  String get filesOperationRenaming;

  /// No description provided for @filesOperationDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting...'**
  String get filesOperationDeleting;

  /// No description provided for @filesOperationPasting.
  ///
  /// In en, this message translates to:
  /// **'Pasting...'**
  String get filesOperationPasting;

  /// No description provided for @filesInvalidName.
  ///
  /// In en, this message translates to:
  /// **'Name cannot contain / or \\ or be . / ..'**
  String get filesInvalidName;

  /// No description provided for @filesActionRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get filesActionRename;

  /// No description provided for @filesActionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get filesActionCopy;

  /// No description provided for @filesActionMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get filesActionMove;

  /// No description provided for @filesActionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get filesActionDelete;

  /// No description provided for @filesActionExtract.
  ///
  /// In en, this message translates to:
  /// **'Extract Here'**
  String get filesActionExtract;

  /// No description provided for @filesActionCompress.
  ///
  /// In en, this message translates to:
  /// **'Compress ZIP'**
  String get filesActionCompress;

  /// No description provided for @filesActionDirectLink.
  ///
  /// In en, this message translates to:
  /// **'Temporary Link'**
  String get filesActionDirectLink;

  /// No description provided for @filesActionSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get filesActionSelect;

  /// No description provided for @filesRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get filesRenameTitle;

  /// No description provided for @filesRenamedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Renamed to \"{name}\"'**
  String filesRenamedSuccess(String name);

  /// No description provided for @filesDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get filesDeleteTitle;

  /// No description provided for @filesDeleteSingleConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String filesDeleteSingleConfirm(String name);

  /// No description provided for @filesDeleteBatchConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {count} selected items?'**
  String filesDeleteBatchConfirm(int count);

  /// No description provided for @filesDeleteTrashAdminNote.
  ///
  /// In en, this message translates to:
  /// **'Deleted items will be moved to the Trash.'**
  String get filesDeleteTrashAdminNote;

  /// No description provided for @filesDeleteTrashUserNote.
  ///
  /// In en, this message translates to:
  /// **'Deleted items can only be recovered by an administrator.'**
  String get filesDeleteTrashUserNote;

  /// No description provided for @filesDeletePermanentNote.
  ///
  /// In en, this message translates to:
  /// **'This storage does not support Trash. Deletion is permanent.'**
  String get filesDeletePermanentNote;

  /// No description provided for @filesDeleteRecursiveNote.
  ///
  /// In en, this message translates to:
  /// **'Selected folders and all files inside them will also be removed.'**
  String get filesDeleteRecursiveNote;

  /// No description provided for @filesDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Deleted successfully'**
  String get filesDeletedSuccess;

  /// No description provided for @filesSelectionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String filesSelectionCount(int count);

  /// No description provided for @filesSelectAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filesSelectAll;

  /// No description provided for @filesDeselectAll.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get filesDeselectAll;

  /// No description provided for @filesClipboardCopied.
  ///
  /// In en, this message translates to:
  /// **'{count} copied · open destination'**
  String filesClipboardCopied(int count);

  /// No description provided for @filesClipboardMoving.
  ///
  /// In en, this message translates to:
  /// **'{count} moving · open destination'**
  String filesClipboardMoving(int count);

  /// No description provided for @filesPasteHere.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get filesPasteHere;

  /// No description provided for @filesPasteSuccess.
  ///
  /// In en, this message translates to:
  /// **'{count} item(s) pasted'**
  String filesPasteSuccess(int count);

  /// No description provided for @filesUnpublishConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Unpublish Directory?'**
  String get filesUnpublishConfirmTitle;

  /// No description provided for @filesUnpublishConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Moving a published top-level directory into a subfolder will automatically unpublish it from the public homepage. Continue?'**
  String get filesUnpublishConfirmMessage;

  /// No description provided for @filesBatchResultSummary.
  ///
  /// In en, this message translates to:
  /// **'{succeeded} succeeded, {failed} failed'**
  String filesBatchResultSummary(int succeeded, int failed);

  /// No description provided for @filesDirectLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Temporary Link'**
  String get filesDirectLinkTitle;

  /// No description provided for @filesDirectLinkExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires at {time}'**
  String filesDirectLinkExpires(String time);

  /// No description provided for @filesDirectLinkCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy Link'**
  String get filesDirectLinkCopy;

  /// No description provided for @filesDirectLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Temporary link copied to clipboard'**
  String get filesDirectLinkCopied;

  /// No description provided for @filesCompressBatchTitle.
  ///
  /// In en, this message translates to:
  /// **'Compress to ZIP'**
  String get filesCompressBatchTitle;

  /// No description provided for @filesCompressBatchHint.
  ///
  /// In en, this message translates to:
  /// **'Archive name (e.g. backup.zip)'**
  String get filesCompressBatchHint;

  /// No description provided for @filesArchiveExtracting.
  ///
  /// In en, this message translates to:
  /// **'Extracting {name}...'**
  String filesArchiveExtracting(String name);

  /// No description provided for @filesArchiveCompressing.
  ///
  /// In en, this message translates to:
  /// **'Compressing into {name}...'**
  String filesArchiveCompressing(String name);

  /// No description provided for @filesArchiveCompleted.
  ///
  /// In en, this message translates to:
  /// **'Archive task completed: {target}'**
  String filesArchiveCompleted(String target);

  /// No description provided for @filesArchiveFailed.
  ///
  /// In en, this message translates to:
  /// **'Archive task failed'**
  String get filesArchiveFailed;

  /// No description provided for @filesArchiveProcessed.
  ///
  /// In en, this message translates to:
  /// **'Processed {size}'**
  String filesArchiveProcessed(String size);

  /// No description provided for @previewOpenAction.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get previewOpenAction;

  /// No description provided for @previewOpenExternal.
  ///
  /// In en, this message translates to:
  /// **'Open With'**
  String get previewOpenExternal;

  /// No description provided for @previewShareFile.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get previewShareFile;

  /// No description provided for @previewDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading...'**
  String get previewDownloading;

  /// No description provided for @previewPreparingOpen.
  ///
  /// In en, this message translates to:
  /// **'Preparing file...'**
  String get previewPreparingOpen;

  /// No description provided for @previewPreparingShare.
  ///
  /// In en, this message translates to:
  /// **'Preparing to share...'**
  String get previewPreparingShare;

  /// No description provided for @previewLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to preview this file.'**
  String get previewLoadFailed;

  /// No description provided for @previewVideoUnsupportedCodec.
  ///
  /// In en, this message translates to:
  /// **'This video can\'t be decoded. Its codec may not be supported.'**
  String get previewVideoUnsupportedCodec;

  /// No description provided for @previewVideoSlowLoading.
  ///
  /// In en, this message translates to:
  /// **'Network is slow, still buffering...'**
  String get previewVideoSlowLoading;

  /// No description provided for @previewVideoLoadTimeout.
  ///
  /// In en, this message translates to:
  /// **'Video loading timed out. Check your network and try again.'**
  String get previewVideoLoadTimeout;

  /// No description provided for @previewContinueWaiting.
  ///
  /// In en, this message translates to:
  /// **'Keep waiting'**
  String get previewContinueWaiting;

  /// No description provided for @previewAudioUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Audio output unavailable or undecodable; playing muted'**
  String get previewAudioUnavailable;

  /// No description provided for @previewAudioTitle.
  ///
  /// In en, this message translates to:
  /// **'Audio Player'**
  String get previewAudioTitle;

  /// No description provided for @previewAudioPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get previewAudioPlaylist;

  /// No description provided for @previewAudioLoop.
  ///
  /// In en, this message translates to:
  /// **'Repeat One'**
  String get previewAudioLoop;

  /// No description provided for @previewPlaybackSpeed.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get previewPlaybackSpeed;

  /// No description provided for @previewVolume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get previewVolume;

  /// No description provided for @previewMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get previewMute;

  /// No description provided for @previewUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get previewUnmute;

  /// No description provided for @previewVolumeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Audio output is unavailable on this device, so volume cannot be adjusted.'**
  String get previewVolumeUnavailable;

  /// No description provided for @previewOpenExternalFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to open this image with another app'**
  String get previewOpenExternalFailed;

  /// No description provided for @previewAudioLoopOn.
  ///
  /// In en, this message translates to:
  /// **'Repeat One: On'**
  String get previewAudioLoopOn;

  /// No description provided for @previewAudioLoopOff.
  ///
  /// In en, this message translates to:
  /// **'Sequential Play'**
  String get previewAudioLoopOff;

  /// No description provided for @previewAudioLoopEnabled.
  ///
  /// In en, this message translates to:
  /// **'Repeat One enabled'**
  String get previewAudioLoopEnabled;

  /// No description provided for @previewAudioLoopDisabled.
  ///
  /// In en, this message translates to:
  /// **'Switched to sequential play'**
  String get previewAudioLoopDisabled;

  /// No description provided for @previewMarkdownRendered.
  ///
  /// In en, this message translates to:
  /// **'Rendered view'**
  String get previewMarkdownRendered;

  /// No description provided for @previewMarkdownSource.
  ///
  /// In en, this message translates to:
  /// **'Source view'**
  String get previewMarkdownSource;

  /// No description provided for @previewCopyText.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get previewCopyText;

  /// No description provided for @previewCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get previewCopied;

  /// No description provided for @previewEditAction.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get previewEditAction;

  /// No description provided for @previewEditSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved successfully'**
  String get previewEditSaved;

  /// No description provided for @previewTextTooLargeTitle.
  ///
  /// In en, this message translates to:
  /// **'File exceeds 100 KiB limit'**
  String get previewTextTooLargeTitle;

  /// No description provided for @previewTextTooLargeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open this file with a system app to view or edit it.'**
  String get previewTextTooLargeSubtitle;

  /// No description provided for @previewImageTooLargeBySizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Image exceeds the 20 MiB preview limit'**
  String get previewImageTooLargeBySizeTitle;

  /// No description provided for @previewImageTooLargeByDimensionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Image is too large to preview ({width} × {height})'**
  String previewImageTooLargeByDimensionsTitle(int width, int height);

  /// No description provided for @previewImageTooLargeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Preview is unavailable in the app. Return to the file list to open it with another app or share it.'**
  String get previewImageTooLargeSubtitle;

  /// No description provided for @vaultImageTooLargeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This vault image cannot be previewed in the app.'**
  String get vaultImageTooLargeSubtitle;

  /// No description provided for @previewEditTooLargeWarning.
  ///
  /// In en, this message translates to:
  /// **'Content exceeds the 100 KiB edit limit. Trim text before saving.'**
  String get previewEditTooLargeWarning;

  /// No description provided for @previewConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'File Modified on Server'**
  String get previewConflictTitle;

  /// No description provided for @previewConflictMessage.
  ///
  /// In en, this message translates to:
  /// **'This file was updated elsewhere since you opened it. Reload the latest version or force overwrite with your changes.'**
  String get previewConflictMessage;

  /// No description provided for @previewConflictReload.
  ///
  /// In en, this message translates to:
  /// **'Reload Latest'**
  String get previewConflictReload;

  /// No description provided for @previewConflictOverwrite.
  ///
  /// In en, this message translates to:
  /// **'Force Overwrite'**
  String get previewConflictOverwrite;

  /// No description provided for @previewDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard Unsaved Changes?'**
  String get previewDiscardTitle;

  /// No description provided for @previewDiscardMessage.
  ///
  /// In en, this message translates to:
  /// **'Your edits have not been saved yet.'**
  String get previewDiscardMessage;

  /// No description provided for @previewDiscardConfirm.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get previewDiscardConfirm;

  /// No description provided for @filesCreateUploadFiles.
  ///
  /// In en, this message translates to:
  /// **'Upload Files'**
  String get filesCreateUploadFiles;

  /// No description provided for @filesCreateUploadFilesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick one or more files from this device'**
  String get filesCreateUploadFilesSubtitle;

  /// No description provided for @filesCreateUploadMedia.
  ///
  /// In en, this message translates to:
  /// **'Upload Photos & Videos'**
  String get filesCreateUploadMedia;

  /// No description provided for @filesCreateUploadMediaSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose photos or videos from your library'**
  String get filesCreateUploadMediaSubtitle;

  /// No description provided for @filesActionDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get filesActionDownload;

  /// No description provided for @transfersTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get transfersTitle;

  /// No description provided for @transfersActiveCount.
  ///
  /// In en, this message translates to:
  /// **'{count} active'**
  String transfersActiveCount(int count);

  /// No description provided for @transfersClearFinished.
  ///
  /// In en, this message translates to:
  /// **'Clear Finished'**
  String get transfersClearFinished;

  /// No description provided for @transfersFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get transfersFilterAll;

  /// No description provided for @transfersFilterActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get transfersFilterActive;

  /// No description provided for @transfersFilterUploads.
  ///
  /// In en, this message translates to:
  /// **'Uploads'**
  String get transfersFilterUploads;

  /// No description provided for @transfersFilterDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get transfersFilterDownloads;

  /// No description provided for @transfersFilterCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get transfersFilterCompleted;

  /// No description provided for @transfersEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No transfers yet'**
  String get transfersEmptyTitle;

  /// No description provided for @transfersEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Upload files or download items from your storages to track progress and resume anytime.'**
  String get transfersEmptySubtitle;

  /// No description provided for @transfersEmptyFilterTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching transfers'**
  String get transfersEmptyFilterTitle;

  /// No description provided for @transfersModeSingle.
  ///
  /// In en, this message translates to:
  /// **'Standard Upload'**
  String get transfersModeSingle;

  /// No description provided for @transfersModeChunked.
  ///
  /// In en, this message translates to:
  /// **'Chunks {done}/{total}'**
  String transfersModeChunked(int done, int total);

  /// No description provided for @transfersModeDirect.
  ///
  /// In en, this message translates to:
  /// **'S3 Direct'**
  String get transfersModeDirect;

  /// No description provided for @transfersModeDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get transfersModeDownload;

  /// No description provided for @transfersStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get transfersStatusQueued;

  /// No description provided for @transfersStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Transferring'**
  String get transfersStatusRunning;

  /// No description provided for @transfersStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get transfersStatusPaused;

  /// No description provided for @transfersStatusConflict.
  ///
  /// In en, this message translates to:
  /// **'Name Conflict'**
  String get transfersStatusConflict;

  /// No description provided for @transfersStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get transfersStatusCompleted;

  /// No description provided for @transfersStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get transfersStatusFailed;

  /// No description provided for @transfersStatusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get transfersStatusCancelled;

  /// No description provided for @transfersActionPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get transfersActionPause;

  /// No description provided for @transfersActionResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get transfersActionResume;

  /// No description provided for @transfersActionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get transfersActionRetry;

  /// No description provided for @transfersActionOverwrite.
  ///
  /// In en, this message translates to:
  /// **'Overwrite'**
  String get transfersActionOverwrite;

  /// No description provided for @transfersActionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get transfersActionCancel;

  /// No description provided for @transfersActionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get transfersActionRemove;

  /// No description provided for @transfersActionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get transfersActionOpen;

  /// No description provided for @transfersActionShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get transfersActionShare;

  /// No description provided for @filesOpenLocationAction.
  ///
  /// In en, this message translates to:
  /// **'Open location'**
  String get filesOpenLocationAction;

  /// No description provided for @filesRevealStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The storage is unavailable or has been removed, so the location could not be opened.'**
  String get filesRevealStorageUnavailable;

  /// No description provided for @filesRevealDirectoryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not open the target folder. Please try again.'**
  String get filesRevealDirectoryUnavailable;

  /// No description provided for @filesRevealNotFound.
  ///
  /// In en, this message translates to:
  /// **'Opened the folder, but \"{name}\" was not found. It may have been moved, deleted, or beyond the automatic search range.'**
  String filesRevealNotFound(String name);

  /// No description provided for @transfersConflictHint.
  ///
  /// In en, this message translates to:
  /// **'A file with this name already exists on the server. Overwrite it?'**
  String get transfersConflictHint;

  /// No description provided for @transfersEnqueuedUploads.
  ///
  /// In en, this message translates to:
  /// **'Added {count} upload(s) to queue'**
  String transfersEnqueuedUploads(int count);

  /// No description provided for @transfersEnqueuedDownloads.
  ///
  /// In en, this message translates to:
  /// **'Added {count} download(s) to queue'**
  String transfersEnqueuedDownloads(int count);

  /// No description provided for @transfersViewQueue.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get transfersViewQueue;

  /// No description provided for @transfersRemoveDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Transfer Record'**
  String get transfersRemoveDialogTitle;

  /// No description provided for @transfersRemoveDialogMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" from the transfer list?'**
  String transfersRemoveDialogMessage(String name);

  /// No description provided for @transfersRemoveDeleteLocal.
  ///
  /// In en, this message translates to:
  /// **'Also delete downloaded local file'**
  String get transfersRemoveDeleteLocal;

  /// No description provided for @transfersFileMissing.
  ///
  /// In en, this message translates to:
  /// **'Downloaded file no longer exists on this device.'**
  String get transfersFileMissing;

  /// No description provided for @transfersTargetFolder.
  ///
  /// In en, this message translates to:
  /// **'To /{path}'**
  String transfersTargetFolder(String path);

  /// No description provided for @transfersTargetRoot.
  ///
  /// In en, this message translates to:
  /// **'To /'**
  String get transfersTargetRoot;

  /// No description provided for @transfersSavedLocally.
  ///
  /// In en, this message translates to:
  /// **'Saved to device'**
  String get transfersSavedLocally;

  /// No description provided for @sharesTitle.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get sharesTitle;

  /// No description provided for @sharesTotalSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} share link(s)'**
  String sharesTotalSummary(int count);

  /// No description provided for @sharesFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get sharesFilterAll;

  /// No description provided for @sharesFilterActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get sharesFilterActive;

  /// No description provided for @sharesFilterExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get sharesFilterExpired;

  /// No description provided for @sharesStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get sharesStatusActive;

  /// No description provided for @sharesStatusExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get sharesStatusExpired;

  /// No description provided for @sharesStatusMissing.
  ///
  /// In en, this message translates to:
  /// **'Target Missing'**
  String get sharesStatusMissing;

  /// No description provided for @sharesPasswordBadge.
  ///
  /// In en, this message translates to:
  /// **'Password Protected'**
  String get sharesPasswordBadge;

  /// No description provided for @sharesCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy Link'**
  String get sharesCopyLink;

  /// No description provided for @sharesLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Share link copied to clipboard'**
  String get sharesLinkCopied;

  /// No description provided for @sharesCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Share'**
  String get sharesCreateTitle;

  /// No description provided for @sharesEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Share'**
  String get sharesEditTitle;

  /// No description provided for @sharesCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create Share'**
  String get sharesCreateAction;

  /// No description provided for @sharesCreatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Share Link Ready'**
  String get sharesCreatedTitle;

  /// No description provided for @sharesUpdatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Share updated'**
  String get sharesUpdatedSuccess;

  /// No description provided for @sharesRemarkLabel.
  ///
  /// In en, this message translates to:
  /// **'Remark (optional)'**
  String get sharesRemarkLabel;

  /// No description provided for @sharesRemarkHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Project Handover'**
  String get sharesRemarkHint;

  /// No description provided for @sharesDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get sharesDescriptionLabel;

  /// No description provided for @sharesDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Supports Markdown notes'**
  String get sharesDescriptionHint;

  /// No description provided for @sharesPasswordProtect.
  ///
  /// In en, this message translates to:
  /// **'Require Access Password'**
  String get sharesPasswordProtect;

  /// No description provided for @sharesPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Access Password'**
  String get sharesPasswordLabel;

  /// No description provided for @sharesPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Enter share access password'**
  String get sharesPasswordHint;

  /// No description provided for @sharesExpiryLabel.
  ///
  /// In en, this message translates to:
  /// **'Expiration'**
  String get sharesExpiryLabel;

  /// No description provided for @sharesExpiryPermanent.
  ///
  /// In en, this message translates to:
  /// **'Never Expires'**
  String get sharesExpiryPermanent;

  /// No description provided for @sharesExpiry1Day.
  ///
  /// In en, this message translates to:
  /// **'1 Day'**
  String get sharesExpiry1Day;

  /// No description provided for @sharesExpiry7Days.
  ///
  /// In en, this message translates to:
  /// **'7 Days'**
  String get sharesExpiry7Days;

  /// No description provided for @sharesExpiry30Days.
  ///
  /// In en, this message translates to:
  /// **'30 Days'**
  String get sharesExpiry30Days;

  /// No description provided for @sharesExpiryCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom Date'**
  String get sharesExpiryCustom;

  /// No description provided for @sharesExpiryInvalid.
  ///
  /// In en, this message translates to:
  /// **'Please select a future expiration date'**
  String get sharesExpiryInvalid;

  /// No description provided for @sharesDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Share'**
  String get sharesDeleteTitle;

  /// No description provided for @sharesDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete share \"{name}\"? Existing links will stop working immediately.'**
  String sharesDeleteConfirm(String name);

  /// No description provided for @sharesDeletedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Share deleted'**
  String get sharesDeletedSuccess;

  /// No description provided for @sharesCleanupAction.
  ///
  /// In en, this message translates to:
  /// **'Clean Expired ({count})'**
  String sharesCleanupAction(int count);

  /// No description provided for @sharesCleanupTitle.
  ///
  /// In en, this message translates to:
  /// **'Clean Up Expired Shares'**
  String get sharesCleanupTitle;

  /// No description provided for @sharesCleanupConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove all {count} expired share records?'**
  String sharesCleanupConfirm(int count);

  /// No description provided for @sharesCleanupSuccess.
  ///
  /// In en, this message translates to:
  /// **'Removed {count} expired share(s)'**
  String sharesCleanupSuccess(int count);

  /// No description provided for @sharesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No share links yet'**
  String get sharesEmptyTitle;

  /// No description provided for @sharesEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Open any file or folder details in Files to create a share link.'**
  String get sharesEmptySubtitle;

  /// No description provided for @sharesProNotice.
  ///
  /// In en, this message translates to:
  /// **'Creating share links requires a Zdir Pro license configured on your server.'**
  String get sharesProNotice;

  /// No description provided for @trashTitle.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get trashTitle;

  /// No description provided for @trashTotalCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String trashTotalCount(int count);

  /// No description provided for @trashSelectAction.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get trashSelectAction;

  /// No description provided for @trashAutoPurgeInDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Auto-purge in 1 day} other{Auto-purge in {days} days}}'**
  String trashAutoPurgeInDays(int days);

  /// No description provided for @trashAutoPurgeSoon.
  ///
  /// In en, this message translates to:
  /// **'Auto-purge soon'**
  String get trashAutoPurgeSoon;

  /// No description provided for @trashRestoreAction.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get trashRestoreAction;

  /// No description provided for @trashPurgeAction.
  ///
  /// In en, this message translates to:
  /// **'Delete Permanently'**
  String get trashPurgeAction;

  /// No description provided for @trashEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Empty Trash'**
  String get trashEmptyAction;

  /// No description provided for @trashRestoredSuccess.
  ///
  /// In en, this message translates to:
  /// **'Restored to /{path}'**
  String trashRestoredSuccess(String path);

  /// No description provided for @trashConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore Name Conflict'**
  String get trashConflictTitle;

  /// No description provided for @trashConflictMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" already exists at the original path. Restore it with a new name instead?'**
  String trashConflictMessage(String name);

  /// No description provided for @trashConflictRenameAction.
  ///
  /// In en, this message translates to:
  /// **'Restore & Rename'**
  String get trashConflictRenameAction;

  /// No description provided for @trashPurgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Permanent Deletion'**
  String get trashPurgeTitle;

  /// No description provided for @trashPurgeSingleConfirm.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete \"{name}\"? This cannot be undone.'**
  String trashPurgeSingleConfirm(String name);

  /// No description provided for @trashPurgeBatchConfirm.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete {count} selected item(s)? This cannot be undone.'**
  String trashPurgeBatchConfirm(int count);

  /// No description provided for @trashPurgedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Permanently deleted'**
  String get trashPurgedSuccess;

  /// No description provided for @trashEmptyDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Empty Trash'**
  String get trashEmptyDialogTitle;

  /// No description provided for @trashEmptyDialogMessage.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete all {count} item(s) in Trash? This cannot be undone.'**
  String trashEmptyDialogMessage(int count);

  /// No description provided for @trashEmptiedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Trash emptied ({count} deleted)'**
  String trashEmptiedSuccess(int count);

  /// No description provided for @trashDeletedBy.
  ///
  /// In en, this message translates to:
  /// **'Deleted by {actor} · {time}'**
  String trashDeletedBy(String actor, String time);

  /// No description provided for @trashEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty'**
  String get trashEmptyTitle;

  /// No description provided for @trashEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Deleted items from local storages are kept here and auto-purged after {days} days.'**
  String trashEmptySubtitle(int days);

  /// No description provided for @webdavTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal WebDAV'**
  String get webdavTitle;

  /// No description provided for @webdavSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Connect WebDAV clients directly to your personal folder using a dedicated password.'**
  String get webdavSubtitle;

  /// No description provided for @webdavEndpointLabel.
  ///
  /// In en, this message translates to:
  /// **'WebDAV Server URL'**
  String get webdavEndpointLabel;

  /// No description provided for @webdavPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'WebDAV Password'**
  String get webdavPasswordLabel;

  /// No description provided for @webdavPasswordUnset.
  ///
  /// In en, this message translates to:
  /// **'Not set yet'**
  String get webdavPasswordUnset;

  /// No description provided for @webdavEnableLabel.
  ///
  /// In en, this message translates to:
  /// **'Enable WebDAV Access'**
  String get webdavEnableLabel;

  /// No description provided for @webdavEnableHelp.
  ///
  /// In en, this message translates to:
  /// **'Allow read/write access via /dav'**
  String get webdavEnableHelp;

  /// No description provided for @webdavCustomPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Custom WebDAV Password (optional)'**
  String get webdavCustomPasswordLabel;

  /// No description provided for @webdavCustomPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'8–128 characters; leave blank to keep current'**
  String get webdavCustomPasswordHint;

  /// No description provided for @webdavRegenerateButton.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get webdavRegenerateButton;

  /// No description provided for @webdavSavedSuccess.
  ///
  /// In en, this message translates to:
  /// **'WebDAV settings saved'**
  String get webdavSavedSuccess;

  /// No description provided for @webdavRegeneratedSuccess.
  ///
  /// In en, this message translates to:
  /// **'New WebDAV password generated'**
  String get webdavRegeneratedSuccess;

  /// No description provided for @webdavCopiedEndpoint.
  ///
  /// In en, this message translates to:
  /// **'WebDAV URL copied'**
  String get webdavCopiedEndpoint;

  /// No description provided for @webdavCopiedUsername.
  ///
  /// In en, this message translates to:
  /// **'Username copied'**
  String get webdavCopiedUsername;

  /// No description provided for @webdavCopiedPassword.
  ///
  /// In en, this message translates to:
  /// **'WebDAV password copied'**
  String get webdavCopiedPassword;

  /// No description provided for @settingsChangePasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get settingsChangePasswordTitle;

  /// No description provided for @settingsChangePasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Other active sessions for this account will be signed out after updating.'**
  String get settingsChangePasswordSubtitle;

  /// No description provided for @settingsCurrentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current Password'**
  String get settingsCurrentPassword;

  /// No description provided for @settingsNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get settingsNewPassword;

  /// No description provided for @settingsConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm New Password'**
  String get settingsConfirmPassword;

  /// No description provided for @settingsPasswordLengthRule.
  ///
  /// In en, this message translates to:
  /// **'Password must be 8–128 characters'**
  String get settingsPasswordLengthRule;

  /// No description provided for @settingsPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get settingsPasswordMismatch;

  /// No description provided for @settingsPasswordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password updated successfully'**
  String get settingsPasswordChanged;

  /// No description provided for @settingsLocalCache.
  ///
  /// In en, this message translates to:
  /// **'Local Cache'**
  String get settingsLocalCache;

  /// No description provided for @settingsClearingCache.
  ///
  /// In en, this message translates to:
  /// **'Clearing...'**
  String get settingsClearingCache;

  /// No description provided for @settingsClearCacheTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear Local Cache'**
  String get settingsClearCacheTitle;

  /// No description provided for @settingsClearCacheConfirm.
  ///
  /// In en, this message translates to:
  /// **'Clear cached image thumbnails and temporary preview files? Downloaded files in Transfers will not be affected.'**
  String get settingsClearCacheConfirm;

  /// No description provided for @settingsCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Local cache cleared'**
  String get settingsCacheCleared;

  /// No description provided for @filesSwitchStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch Storage'**
  String get filesSwitchStorageTitle;

  /// No description provided for @filesStorageTypeLocal.
  ///
  /// In en, this message translates to:
  /// **'Local Storage'**
  String get filesStorageTypeLocal;

  /// No description provided for @filesStorageTypeS3.
  ///
  /// In en, this message translates to:
  /// **'S3 Object Storage'**
  String get filesStorageTypeS3;

  /// No description provided for @filesStorageTypeWebdav.
  ///
  /// In en, this message translates to:
  /// **'WebDAV'**
  String get filesStorageTypeWebdav;

  /// No description provided for @filesStorageTypeSftp.
  ///
  /// In en, this message translates to:
  /// **'SFTP'**
  String get filesStorageTypeSftp;

  /// No description provided for @filesStorageType115.
  ///
  /// In en, this message translates to:
  /// **'115 Cloud'**
  String get filesStorageType115;

  /// No description provided for @filesMoreActionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get filesMoreActionsTooltip;

  /// No description provided for @navOfflineDownloads.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get navOfflineDownloads;

  /// No description provided for @navVault.
  ///
  /// In en, this message translates to:
  /// **'Vault'**
  String get navVault;

  /// No description provided for @navManage.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get navManage;

  /// No description provided for @navSystemStatus.
  ///
  /// In en, this message translates to:
  /// **'System Status'**
  String get navSystemStatus;

  /// No description provided for @navGroupPrimary.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get navGroupPrimary;

  /// No description provided for @navGroupManage.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get navGroupManage;

  /// No description provided for @proFeatureUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'This feature is not currently enabled on this Zdir5 server and requires a matching server license.'**
  String get proFeatureUnavailableMessage;

  /// No description provided for @proFeatureRefreshStatus.
  ///
  /// In en, this message translates to:
  /// **'Refresh Status'**
  String get proFeatureRefreshStatus;

  /// No description provided for @vaultProNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Vault Unavailable'**
  String get vaultProNoticeTitle;

  /// No description provided for @vaultComingSoonTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Vault Coming Next'**
  String get vaultComingSoonTitle;

  /// No description provided for @vaultComingSoonSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Phase 2 Stage 2 will add encrypted browsing, Face ID / biometric lock, and background privacy blur.'**
  String get vaultComingSoonSubtitle;

  /// No description provided for @manageHubSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Access shares, trash, and server status'**
  String get manageHubSubtitle;

  /// No description provided for @manageSectionResources.
  ///
  /// In en, this message translates to:
  /// **'Distribution & Cleanup'**
  String get manageSectionResources;

  /// No description provided for @manageSectionServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get manageSectionServer;

  /// No description provided for @manageSharesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage share links, passcodes, and expiration'**
  String get manageSharesSubtitle;

  /// No description provided for @manageTrashSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Restore deleted items or purge to free disk space'**
  String get manageTrashSubtitle;

  /// No description provided for @manageSystemStatusSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Monitor CPU, memory, disks, and services'**
  String get manageSystemStatusSubtitle;

  /// No description provided for @manageCountItems.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String manageCountItems(int count);

  /// No description provided for @transfersLocalSegment.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get transfersLocalSegment;

  /// No description provided for @offlineProNoticeTitle.
  ///
  /// In en, this message translates to:
  /// **'Offline Downloads Unavailable'**
  String get offlineProNoticeTitle;

  /// No description provided for @offlineActiveCount.
  ///
  /// In en, this message translates to:
  /// **'{count} offline download(s) active'**
  String offlineActiveCount(int count);

  /// No description provided for @offlineEngineChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking engine status...'**
  String get offlineEngineChecking;

  /// No description provided for @offlineEngineRunningQuota.
  ///
  /// In en, this message translates to:
  /// **'Running · {count}/{max} tasks'**
  String offlineEngineRunningQuota(int count, int max);

  /// No description provided for @offlineEngineStoppedQuota.
  ///
  /// In en, this message translates to:
  /// **'Stopped · {count}/{max} tasks'**
  String offlineEngineStoppedQuota(int count, int max);

  /// No description provided for @offlineEngineNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'aria2-next engine is not installed on server'**
  String get offlineEngineNotInstalled;

  /// No description provided for @offlineEngineStartAction.
  ///
  /// In en, this message translates to:
  /// **'Start Engine'**
  String get offlineEngineStartAction;

  /// No description provided for @offlineEngineStopAction.
  ///
  /// In en, this message translates to:
  /// **'Stop Engine'**
  String get offlineEngineStopAction;

  /// No description provided for @offlineEngineStarted.
  ///
  /// In en, this message translates to:
  /// **'Offline download engine started'**
  String get offlineEngineStarted;

  /// No description provided for @offlineEngineStopped.
  ///
  /// In en, this message translates to:
  /// **'Offline download engine stopped'**
  String get offlineEngineStopped;

  /// No description provided for @offlineNewTaskAction.
  ///
  /// In en, this message translates to:
  /// **'New Offline Download'**
  String get offlineNewTaskAction;

  /// No description provided for @offlinePasteAction.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get offlinePasteAction;

  /// No description provided for @offlineFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get offlineFilterAll;

  /// No description provided for @offlineFilterActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get offlineFilterActive;

  /// No description provided for @offlineFilterCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get offlineFilterCompleted;

  /// No description provided for @offlineFilterFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get offlineFilterFailed;

  /// No description provided for @offlineEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Offline Downloads'**
  String get offlineEmptyTitle;

  /// No description provided for @offlineEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add HTTP/HTTPS URLs, magnet links, or .torrent files to download directly onto your server.'**
  String get offlineEmptySubtitle;

  /// No description provided for @offlineFilterEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching offline tasks'**
  String get offlineFilterEmptyTitle;

  /// No description provided for @offlineStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get offlineStatusPending;

  /// No description provided for @offlineStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get offlineStatusActive;

  /// No description provided for @offlineStatusWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get offlineStatusWaiting;

  /// No description provided for @offlineStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get offlineStatusPaused;

  /// No description provided for @offlineStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get offlineStatusCompleted;

  /// No description provided for @offlineStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get offlineStatusFailed;

  /// No description provided for @offlineStatusUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get offlineStatusUnknown;

  /// No description provided for @offlineSavedTarget.
  ///
  /// In en, this message translates to:
  /// **'Save to /{path}'**
  String offlineSavedTarget(String path);

  /// No description provided for @offlineCopyLinkAction.
  ///
  /// In en, this message translates to:
  /// **'Copy URL'**
  String get offlineCopyLinkAction;

  /// No description provided for @offlineSourceCopied.
  ///
  /// In en, this message translates to:
  /// **'Download URL copied'**
  String get offlineSourceCopied;

  /// No description provided for @offlineDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Offline Task'**
  String get offlineDeleteTitle;

  /// No description provided for @offlineDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete offline task \"{name}\"?'**
  String offlineDeleteConfirm(String name);

  /// No description provided for @offlineDeleteFilesOption.
  ///
  /// In en, this message translates to:
  /// **'Also delete downloaded files on server disk'**
  String get offlineDeleteFilesOption;

  /// No description provided for @offlineTaskDeleted.
  ///
  /// In en, this message translates to:
  /// **'Offline task deleted'**
  String get offlineTaskDeleted;

  /// No description provided for @offlineTaskCreated.
  ///
  /// In en, this message translates to:
  /// **'Offline download task created'**
  String get offlineTaskCreated;

  /// No description provided for @offlineCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'New Offline Download'**
  String get offlineCreateTitle;

  /// No description provided for @offlineCreateConfirm.
  ///
  /// In en, this message translates to:
  /// **'Start Download'**
  String get offlineCreateConfirm;

  /// No description provided for @offlineSourceModeUri.
  ///
  /// In en, this message translates to:
  /// **'URL / Magnet'**
  String get offlineSourceModeUri;

  /// No description provided for @offlineSourceModeTorrent.
  ///
  /// In en, this message translates to:
  /// **'Torrent File'**
  String get offlineSourceModeTorrent;

  /// No description provided for @offlineSourceUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Download URL or Magnet Link'**
  String get offlineSourceUrlLabel;

  /// No description provided for @offlineSourceUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://... or magnet:?xt=urn:btih:...'**
  String get offlineSourceUrlHint;

  /// No description provided for @offlinePickTorrentAction.
  ///
  /// In en, this message translates to:
  /// **'Select .torrent File'**
  String get offlinePickTorrentAction;

  /// No description provided for @offlineTorrentLimitHint.
  ///
  /// In en, this message translates to:
  /// **'Single .torrent file up to 512 KiB'**
  String get offlineTorrentLimitHint;

  /// No description provided for @offlineTorrentTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Invalid torrent file or exceeds 512 KiB limit'**
  String get offlineTorrentTooLarge;

  /// No description provided for @offlineTorrentRequired.
  ///
  /// In en, this message translates to:
  /// **'Please pick a .torrent file first'**
  String get offlineTorrentRequired;

  /// No description provided for @offlineSourceRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a download URL or magnet link'**
  String get offlineSourceRequired;

  /// No description provided for @offlineTargetStorageLabel.
  ///
  /// In en, this message translates to:
  /// **'Local Storage'**
  String get offlineTargetStorageLabel;

  /// No description provided for @offlineNoLocalStorage.
  ///
  /// In en, this message translates to:
  /// **'No enabled local storage found. Offline downloads require a local storage.'**
  String get offlineNoLocalStorage;

  /// No description provided for @offlineNoLocalStorageShort.
  ///
  /// In en, this message translates to:
  /// **'No storage'**
  String get offlineNoLocalStorageShort;

  /// No description provided for @offlineTargetDirLabel.
  ///
  /// In en, this message translates to:
  /// **'Save Folder'**
  String get offlineTargetDirLabel;

  /// No description provided for @offlineTargetRootOption.
  ///
  /// In en, this message translates to:
  /// **'Storage root / (whole storage)'**
  String get offlineTargetRootOption;

  /// No description provided for @offlineRootUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This server version does not support saving to the storage root. Upgrade Zdir5 or choose a top-level folder.'**
  String get offlineRootUnsupported;

  /// No description provided for @offlineNoTargetDir.
  ///
  /// In en, this message translates to:
  /// **'Invalid save folder. Choose a top-level folder or the storage root.'**
  String get offlineNoTargetDir;

  /// No description provided for @offlineNoTargetDirShort.
  ///
  /// In en, this message translates to:
  /// **'No folders'**
  String get offlineNoTargetDirShort;

  /// No description provided for @settingsBiometricLockTitle.
  ///
  /// In en, this message translates to:
  /// **'Biometric App Lock'**
  String get settingsBiometricLockTitle;

  /// No description provided for @biometricModeOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get biometricModeOff;

  /// No description provided for @biometricModeVaultOnly.
  ///
  /// In en, this message translates to:
  /// **'Vault Only'**
  String get biometricModeVaultOnly;

  /// No description provided for @biometricModeAppWide.
  ///
  /// In en, this message translates to:
  /// **'Entire App'**
  String get biometricModeAppWide;

  /// No description provided for @biometricPromptApp.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to unlock Zdir5'**
  String get biometricPromptApp;

  /// No description provided for @biometricPromptVault.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to access Encrypted Vault'**
  String get biometricPromptVault;

  /// No description provided for @biometricPromptSettings.
  ///
  /// In en, this message translates to:
  /// **'Authenticate to update lock settings'**
  String get biometricPromptSettings;

  /// No description provided for @biometricAppLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Zdir5 is Locked'**
  String get biometricAppLockedTitle;

  /// No description provided for @biometricAppLockedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Verify with Face ID, fingerprint, or device passcode to continue.'**
  String get biometricAppLockedSubtitle;

  /// No description provided for @biometricUnlockButton.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get biometricUnlockButton;

  /// No description provided for @biometricUnavailableOrCancelled.
  ///
  /// In en, this message translates to:
  /// **'Authentication cancelled or unsupported on this device'**
  String get biometricUnavailableOrCancelled;

  /// No description provided for @settingsBiometricUpdated.
  ///
  /// In en, this message translates to:
  /// **'Biometric lock settings updated'**
  String get settingsBiometricUpdated;

  /// No description provided for @biometricNativeTitle.
  ///
  /// In en, this message translates to:
  /// **'Authentication required'**
  String get biometricNativeTitle;

  /// No description provided for @biometricNativeHint.
  ///
  /// In en, this message translates to:
  /// **'Verify identity'**
  String get biometricNativeHint;

  /// No description provided for @biometricNativeCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get biometricNativeCancel;

  /// No description provided for @biometricNativeNotRecognized.
  ///
  /// In en, this message translates to:
  /// **'Not recognized. Try again.'**
  String get biometricNativeNotRecognized;

  /// No description provided for @biometricNativeSuccess.
  ///
  /// In en, this message translates to:
  /// **'Success'**
  String get biometricNativeSuccess;

  /// No description provided for @biometricNativeBiometricRequired.
  ///
  /// In en, this message translates to:
  /// **'Biometric required'**
  String get biometricNativeBiometricRequired;

  /// No description provided for @biometricNativeDeviceCredentialsRequired.
  ///
  /// In en, this message translates to:
  /// **'Device credentials required'**
  String get biometricNativeDeviceCredentialsRequired;

  /// No description provided for @biometricNativeDeviceCredentialsSetupDescription.
  ///
  /// In en, this message translates to:
  /// **'Set up a screen lock first'**
  String get biometricNativeDeviceCredentialsSetupDescription;

  /// No description provided for @biometricNativeGoToSettings.
  ///
  /// In en, this message translates to:
  /// **'Go to settings'**
  String get biometricNativeGoToSettings;

  /// No description provided for @biometricNativeGoToSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is not set up on your device. Go to \'Settings > Security\' to add biometric authentication.'**
  String get biometricNativeGoToSettingsDescription;

  /// No description provided for @biometricNativeLockOut.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is disabled. Please lock and unlock your screen to enable it.'**
  String get biometricNativeLockOut;

  /// No description provided for @biometricNativeIosGoToSettingsDescription.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is not set up on your device. Please either enable Touch ID or Face ID on your phone.'**
  String get biometricNativeIosGoToSettingsDescription;

  /// No description provided for @biometricNativeFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Use Passcode'**
  String get biometricNativeFallbackTitle;

  /// No description provided for @biometricNativeOkButton.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get biometricNativeOkButton;

  /// No description provided for @vaultBiometricGateTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault Access Protected'**
  String get vaultBiometricGateTitle;

  /// No description provided for @vaultBiometricGateSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity with biometrics to open Encrypted Vault.'**
  String get vaultBiometricGateSubtitle;

  /// No description provided for @vaultInitTitle.
  ///
  /// In en, this message translates to:
  /// **'Initialize Encrypted Vault'**
  String get vaultInitTitle;

  /// No description provided for @vaultInitSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set a dedicated master password (6–128 chars). Keep it safe — lost passwords cannot be recovered.'**
  String get vaultInitSubtitle;

  /// No description provided for @vaultInitAction.
  ///
  /// In en, this message translates to:
  /// **'Initialize & Unlock'**
  String get vaultInitAction;

  /// No description provided for @vaultLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Vault Locked'**
  String get vaultLockedTitle;

  /// No description provided for @vaultLockedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your vault password to unlock. Auto-locks after 30 minutes of inactivity and wipes local temp cache.'**
  String get vaultLockedSubtitle;

  /// No description provided for @vaultLockedReadOnlySubtitle.
  ///
  /// In en, this message translates to:
  /// **'This server is currently in read-only mode. Unlock to browse and download existing encrypted files.'**
  String get vaultLockedReadOnlySubtitle;

  /// No description provided for @vaultPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Vault Password'**
  String get vaultPasswordLabel;

  /// No description provided for @vaultPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'6–128 characters'**
  String get vaultPasswordHint;

  /// No description provided for @vaultPasswordLengthRule.
  ///
  /// In en, this message translates to:
  /// **'Vault password must be 6–128 characters'**
  String get vaultPasswordLengthRule;

  /// No description provided for @vaultUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock Vault'**
  String get vaultUnlockAction;

  /// No description provided for @vaultBiometricUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock with Face ID / Fingerprint'**
  String get vaultBiometricUnlockAction;

  /// No description provided for @vaultOrUsePassword.
  ///
  /// In en, this message translates to:
  /// **'or use password'**
  String get vaultOrUsePassword;

  /// No description provided for @vaultEnableBiometricUnlock.
  ///
  /// In en, this message translates to:
  /// **'Securely store password for biometric quick unlock'**
  String get vaultEnableBiometricUnlock;

  /// No description provided for @vaultReadOnlyBanner.
  ///
  /// In en, this message translates to:
  /// **'Read-only mode: browsing, preview, and download remain available.'**
  String get vaultReadOnlyBanner;

  /// No description provided for @vaultSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search encrypted files or folders...'**
  String get vaultSearchHint;

  /// No description provided for @vaultEmptyDirTitle.
  ///
  /// In en, this message translates to:
  /// **'This Folder is Empty'**
  String get vaultEmptyDirTitle;

  /// No description provided for @vaultEmptyDirSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Uploaded files are encrypted automatically. Local preview caches are wiped on lock.'**
  String get vaultEmptyDirSubtitle;

  /// No description provided for @vaultUploadEncryptedHint.
  ///
  /// In en, this message translates to:
  /// **'Encrypted streaming upload (5 MiB chunks for large files)'**
  String get vaultUploadEncryptedHint;

  /// No description provided for @vaultUploadSuccess.
  ///
  /// In en, this message translates to:
  /// **'Encrypted upload complete: {name}'**
  String vaultUploadSuccess(String name);

  /// No description provided for @vaultUploadQueueTitle.
  ///
  /// In en, this message translates to:
  /// **'Upload Queue'**
  String get vaultUploadQueueTitle;

  /// No description provided for @vaultUploadQueueEmpty.
  ///
  /// In en, this message translates to:
  /// **'No upload tasks'**
  String get vaultUploadQueueEmpty;

  /// No description provided for @vaultUploadSummaryUploading.
  ///
  /// In en, this message translates to:
  /// **'Encrypting upload {current}/{total}'**
  String vaultUploadSummaryUploading(int current, int total);

  /// No description provided for @vaultUploadSummaryDone.
  ///
  /// In en, this message translates to:
  /// **'Encrypted uploads {succeeded}/{total}'**
  String vaultUploadSummaryDone(int succeeded, int total);

  /// No description provided for @vaultUploadPendingCount.
  ///
  /// In en, this message translates to:
  /// **'{count} pending'**
  String vaultUploadPendingCount(int count);

  /// No description provided for @vaultUploadViewQueue.
  ///
  /// In en, this message translates to:
  /// **'View queue'**
  String get vaultUploadViewQueue;

  /// No description provided for @vaultUploadStatusUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading'**
  String get vaultUploadStatusUploading;

  /// No description provided for @vaultUploadActionSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get vaultUploadActionSkip;

  /// No description provided for @vaultUploadActionCancelAll.
  ///
  /// In en, this message translates to:
  /// **'Cancel All'**
  String get vaultUploadActionCancelAll;

  /// No description provided for @vaultPreparingPreview.
  ///
  /// In en, this message translates to:
  /// **'Decrypting for preview...'**
  String get vaultPreparingPreview;

  /// No description provided for @vaultDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Permanently Delete'**
  String get vaultDeleteTitle;

  /// No description provided for @vaultDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete \"{name}\"? Vault files bypass Trash and cannot be recovered.'**
  String vaultDeleteConfirm(String name);

  /// No description provided for @vaultDeleteBatchConfirm.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete {count} selected item(s)? Vault files bypass Trash and cannot be recovered.'**
  String vaultDeleteBatchConfirm(int count);

  /// No description provided for @vaultChangePasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Change Vault Password'**
  String get vaultChangePasswordTitle;

  /// No description provided for @vaultChangePasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Re-wraps the master key without re-encrypting files; other vault sessions will expire.'**
  String get vaultChangePasswordSubtitle;

  /// No description provided for @vaultPasswordChangedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Vault password updated'**
  String get vaultPasswordChangedSuccess;

  /// No description provided for @vaultClearBiometricTitle.
  ///
  /// In en, this message translates to:
  /// **'Disable Biometric Quick Unlock'**
  String get vaultClearBiometricTitle;

  /// No description provided for @vaultClearBiometricSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Remove saved vault password from device Keychain/Keystore'**
  String get vaultClearBiometricSubtitle;

  /// No description provided for @vaultBiometricCleared.
  ///
  /// In en, this message translates to:
  /// **'Saved vault password removed'**
  String get vaultBiometricCleared;

  /// No description provided for @vaultLockNowAction.
  ///
  /// In en, this message translates to:
  /// **'Lock Now'**
  String get vaultLockNowAction;

  /// No description provided for @vaultLockNowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Destroy vault session and immediately wipe decrypted local cache'**
  String get vaultLockNowSubtitle;

  /// No description provided for @vaultLockedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Vault locked and decrypted cache cleared'**
  String get vaultLockedSuccess;

  /// No description provided for @systemStatusAutoRefreshOn.
  ///
  /// In en, this message translates to:
  /// **'Auto-refresh every 5s'**
  String get systemStatusAutoRefreshOn;

  /// No description provided for @systemStatusAutoRefreshPaused.
  ///
  /// In en, this message translates to:
  /// **'Auto-refresh paused'**
  String get systemStatusAutoRefreshPaused;

  /// No description provided for @systemStatusUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String systemStatusUpdatedAt(String time);

  /// No description provided for @systemStatusOverviewSection.
  ///
  /// In en, this message translates to:
  /// **'Server & Host'**
  String get systemStatusOverviewSection;

  /// No description provided for @systemStatusZdirVersion.
  ///
  /// In en, this message translates to:
  /// **'Zdir Version'**
  String get systemStatusZdirVersion;

  /// No description provided for @systemStatusUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime'**
  String get systemStatusUptime;

  /// No description provided for @systemStatusOs.
  ///
  /// In en, this message translates to:
  /// **'Operating System'**
  String get systemStatusOs;

  /// No description provided for @systemStatusArchCores.
  ///
  /// In en, this message translates to:
  /// **'{arch} · {cores} cores'**
  String systemStatusArchCores(String arch, int cores);

  /// No description provided for @systemStatusKernel.
  ///
  /// In en, this message translates to:
  /// **'Kernel'**
  String get systemStatusKernel;

  /// No description provided for @systemStatusCpuModel.
  ///
  /// In en, this message translates to:
  /// **'Processor'**
  String get systemStatusCpuModel;

  /// No description provided for @systemStatusResourcesSection.
  ///
  /// In en, this message translates to:
  /// **'Live Resources'**
  String get systemStatusResourcesSection;

  /// No description provided for @systemStatusCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU Usage'**
  String get systemStatusCpu;

  /// No description provided for @systemStatusMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get systemStatusMemory;

  /// No description provided for @systemStatusLoad.
  ///
  /// In en, this message translates to:
  /// **'Load Average'**
  String get systemStatusLoad;

  /// No description provided for @systemStatusLoadHint.
  ///
  /// In en, this message translates to:
  /// **'1 / 5 / 15 min'**
  String get systemStatusLoadHint;

  /// No description provided for @systemStatusScopeHost.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get systemStatusScopeHost;

  /// No description provided for @systemStatusScopeContainer.
  ///
  /// In en, this message translates to:
  /// **'Container'**
  String get systemStatusScopeContainer;

  /// No description provided for @systemStatusCpuLimitCores.
  ///
  /// In en, this message translates to:
  /// **'Limit {limit} cores'**
  String systemStatusCpuLimitCores(String limit);

  /// No description provided for @systemStatusMemoryAvailable.
  ///
  /// In en, this message translates to:
  /// **'{size} available'**
  String systemStatusMemoryAvailable(String size);

  /// No description provided for @systemStatusDisksSection.
  ///
  /// In en, this message translates to:
  /// **'Disk Storage'**
  String get systemStatusDisksSection;

  /// No description provided for @systemStatusDiskFree.
  ///
  /// In en, this message translates to:
  /// **'{size} free'**
  String systemStatusDiskFree(String size);

  /// No description provided for @systemStatusDisksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No mounted disk metrics available'**
  String get systemStatusDisksEmpty;

  /// No description provided for @systemStatusProcessSection.
  ///
  /// In en, this message translates to:
  /// **'Process & Services'**
  String get systemStatusProcessSection;

  /// No description provided for @systemStatusZdirProcess.
  ///
  /// In en, this message translates to:
  /// **'Zdir Server'**
  String get systemStatusZdirProcess;

  /// No description provided for @systemStatusProcessMeta.
  ///
  /// In en, this message translates to:
  /// **'Heap {heap} · {goroutines} goroutines'**
  String systemStatusProcessMeta(String heap, int goroutines);

  /// No description provided for @systemStatusServiceDownloads.
  ///
  /// In en, this message translates to:
  /// **'Offline Downloads (aria2-next)'**
  String get systemStatusServiceDownloads;

  /// No description provided for @systemStatusServiceTransfers.
  ///
  /// In en, this message translates to:
  /// **'Cross-Cloud Transfer (rclone)'**
  String get systemStatusServiceTransfers;

  /// No description provided for @systemStatusServiceTunnel.
  ///
  /// In en, this message translates to:
  /// **'Tunnel (cloudflared)'**
  String get systemStatusServiceTunnel;

  /// No description provided for @systemStatusStateRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get systemStatusStateRunning;

  /// No description provided for @systemStatusStateIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get systemStatusStateIdle;

  /// No description provided for @systemStatusStateStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get systemStatusStateStopped;

  /// No description provided for @systemStatusStateNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get systemStatusStateNotInstalled;

  /// No description provided for @systemStatusStateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get systemStatusStateUnavailable;

  /// No description provided for @systemStatusUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available on this host'**
  String get systemStatusUnavailable;

  /// No description provided for @shareInboxTitle.
  ///
  /// In en, this message translates to:
  /// **'Send to Zdir5'**
  String get shareInboxTitle;

  /// No description provided for @shareInboxFileSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} file(s) · {size}'**
  String shareInboxFileSummary(int count, String size);

  /// No description provided for @shareInboxTargetStorage.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get shareInboxTargetStorage;

  /// No description provided for @shareInboxTargetVault.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Vault'**
  String get shareInboxTargetVault;

  /// No description provided for @shareInboxStorageLabel.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get shareInboxStorageLabel;

  /// No description provided for @shareInboxFolderLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get shareInboxFolderLabel;

  /// No description provided for @shareInboxRootFolder.
  ///
  /// In en, this message translates to:
  /// **'Root (/)'**
  String get shareInboxRootFolder;

  /// No description provided for @shareInboxNoEligibleStorage.
  ///
  /// In en, this message translates to:
  /// **'No enabled uploadable Local or S3 storage is available.'**
  String get shareInboxNoEligibleStorage;

  /// No description provided for @shareInboxVaultUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Vault is unavailable or not initialized on this server.'**
  String get shareInboxVaultUnavailable;

  /// No description provided for @shareInboxVaultReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Vault is currently in read-only mode and cannot accept uploads.'**
  String get shareInboxVaultReadOnly;

  /// No description provided for @shareInboxVaultLockedHint.
  ///
  /// In en, this message translates to:
  /// **'Vault is locked. Unlock to encrypt and upload.'**
  String get shareInboxVaultLockedHint;

  /// No description provided for @shareInboxUploadAction.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get shareInboxUploadAction;

  /// No description provided for @shareInboxVaultUploadAction.
  ///
  /// In en, this message translates to:
  /// **'Encrypt & Upload'**
  String get shareInboxVaultUploadAction;

  /// No description provided for @shareInboxQueuedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Queued {count} file(s) for upload'**
  String shareInboxQueuedSuccess(int count);

  /// No description provided for @shareInboxVaultUploading.
  ///
  /// In en, this message translates to:
  /// **'Encrypting & uploading ({current}/{total})...'**
  String shareInboxVaultUploading(int current, int total);

  /// No description provided for @shareInboxVaultUploadDone.
  ///
  /// In en, this message translates to:
  /// **'Encrypted & uploaded {count} file(s) to Vault'**
  String shareInboxVaultUploadDone(int count);

  /// No description provided for @shareInboxVaultUploadPartial.
  ///
  /// In en, this message translates to:
  /// **'Uploaded {succeeded}, {failed} failed'**
  String shareInboxVaultUploadPartial(int succeeded, int failed);

  /// No description provided for @shareInboxSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Zdir5 before uploading shared files'**
  String get shareInboxSignInRequired;

  /// No description provided for @settingsAboutSection.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAboutSection;

  /// No description provided for @settingsCheckUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Check for Updates'**
  String get settingsCheckUpdateTitle;

  /// No description provided for @settingsCheckingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get settingsCheckingUpdate;

  /// No description provided for @updateAvailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Available'**
  String get updateAvailableTitle;

  /// No description provided for @updateCurrentToLatest.
  ///
  /// In en, this message translates to:
  /// **'v{current} → v{latest}'**
  String updateCurrentToLatest(String current, String latest);

  /// No description provided for @updateNoNotesFallback.
  ///
  /// In en, this message translates to:
  /// **'A new version is available. Open your browser to download the latest APK.'**
  String get updateNoNotesFallback;

  /// No description provided for @updateDownloadAction.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get updateDownloadAction;

  /// No description provided for @updateLaterAction.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateLaterAction;

  /// No description provided for @updateSkipVersionAction.
  ///
  /// In en, this message translates to:
  /// **'Skip This Version'**
  String get updateSkipVersionAction;

  /// No description provided for @updateAlreadyLatest.
  ///
  /// In en, this message translates to:
  /// **'You are on the latest version (v{version})'**
  String updateAlreadyLatest(String version);

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to check for updates. Please try again later.'**
  String get updateCheckFailed;

  /// No description provided for @updateOpenBrowserFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to open browser. Please visit the download page manually.'**
  String get updateOpenBrowserFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
