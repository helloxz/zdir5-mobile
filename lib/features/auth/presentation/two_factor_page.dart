import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/l10n/backend_error_mapper.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/theme/cloud_air_tokens.dart';
import '../../../shared/widgets/brand_mark.dart';
import '../../../shared/widgets/cloud_air_card.dart';
import 'auth_controller.dart';

/// Second-step authentication page for administrator TOTP / recovery codes.
class TwoFactorPage extends ConsumerStatefulWidget {
  const TwoFactorPage({super.key});

  @override
  ConsumerState<TwoFactorPage> createState() => _TwoFactorPageState();
}

class _TwoFactorPageState extends ConsumerState<TwoFactorPage> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _submitting = false;
  String? _errorKey;
  int? _retryAfterSeconds;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _errorKey = null;
      _retryAfterSeconds = null;
    });

    try {
      await ref
          .read(authControllerProvider.notifier)
          .verifyTwoFactor(_codeController.text);
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _errorKey = err.errorKey;
        _retryAfterSeconds = err.retryAfterSeconds;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorKey = 'ui.errors.network';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.cloudAir;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context);
    final serverName = ref.watch(authControllerProvider).server?.name;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandMark(size: 52)),
                  const SizedBox(height: 16),
                  Text(
                    l10n.twoFactorTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: tokens.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    serverName != null
                        ? '$serverName · ${l10n.twoFactorSubtitle}'
                        : l10n.twoFactorSubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: tokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  CloudAirCard(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _codeController,
                            enabled: !_submitting,
                            autofocus: true,
                            autocorrect: false,
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _submit(),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? l10n.validationRequired
                                : null,
                            decoration: InputDecoration(
                              labelText: l10n.twoFactorCodeLabel,
                              hintText: l10n.twoFactorCodeHint,
                              prefixIcon: const Icon(
                                LucideIcons.keyRound,
                                size: 18,
                              ),
                            ),
                          ),
                          if (_errorKey != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.danger.withValues(alpha: 0.11),
                                borderRadius: BorderRadius.circular(
                                    CloudAirTokens.radiusItem),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    LucideIcons.circleAlert,
                                    size: 16,
                                    color: tokens.danger,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      BackendErrorMapper.translate(
                                        _errorKey!,
                                        locale,
                                        retryAfterSeconds: _retryAfterSeconds,
                                      ),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: tokens.danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _submitting ? null : _submit,
                            child: _submitting
                                ? Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(l10n.twoFactorVerifying),
                                    ],
                                  )
                                : Text(l10n.twoFactorVerifyButton),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: _submitting
                                ? null
                                : () => ref
                                    .read(authControllerProvider.notifier)
                                    .cancelTwoFactor(),
                            child: Text(l10n.twoFactorBackToLogin),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
