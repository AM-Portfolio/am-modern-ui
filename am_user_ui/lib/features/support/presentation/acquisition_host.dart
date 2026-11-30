import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:am_design_system/am_design_system.dart';

import '../data/acquisition_api_service.dart';

/// Required post-login acquisition channel picker (no Skip).
class AcquisitionHost {
  AcquisitionHost._();

  static bool _inFlight = false;

  static const _presets = <(String, String)>[
    ('google', 'Google'),
    ('college', 'College'),
    ('linkedin', 'LinkedIn'),
    ('instagram', 'Instagram'),
    ('referral', 'Referral'),
    ('other', 'Other'),
  ];

  static Future<void> maybeShow(BuildContext context, String userId) async {
    if (_inFlight || userId.isEmpty || !context.mounted) return;
    _inFlight = true;
    try {
      final dio = Dio(
        BaseOptions(
          baseUrl: AcquisitionApiService.baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          extra: kIsWeb ? const {'withCredentials': true} : null,
        ),
      );
      AuthProviders.attachAuthInterceptor(dio);
      final api = AcquisitionApiService(dio);
      final me = await api.getMe();
      final existing = me['acquisition_source']?.toString().trim() ?? '';
      if (existing.isNotEmpty) return;
      if (!context.mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => _AcquisitionDialog(api: api),
      );
    } catch (_) {
      // Best-effort; do not block the shell.
    } finally {
      _inFlight = false;
    }
  }
}

class _AcquisitionDialog extends StatefulWidget {
  const _AcquisitionDialog({required this.api});

  final AcquisitionApiService api;

  @override
  State<_AcquisitionDialog> createState() => _AcquisitionDialogState();
}

class _AcquisitionDialogState extends State<_AcquisitionDialog> {
  String? _source;
  final _detailController = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _detailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final source = _source;
    if (source == null) {
      setState(() => _error = 'Please choose how you found us');
      return;
    }
    final detail = _detailController.text.trim();
    if (source == 'other' && detail.isEmpty) {
      setState(() => _error = 'Please describe how you found us');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.setAcquisition(
        source: source,
        detail: source == 'other' ? detail : null,
      );
      if (mounted) Navigator.of(context).pop();
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response!.data['detail'] ??
                  e.response!.data['message'] ??
                  e.message)
              ?.toString()
          : e.message;
      setState(() => _error = msg ?? 'Could not save. Try again.');
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('How did you find Asrax?'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Tell us so we can improve onboarding. This can’t be skipped.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (value, label) in AcquisitionHost._presets)
                    ChoiceChip(
                      label: Text(label),
                      selected: _source == value,
                      onSelected: _saving
                          ? null
                          : (_) => setState(() {
                                _source = value;
                                _error = null;
                              }),
                    ),
                ],
              ),
              if (_source == 'other') ...[
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _detailController,
                  enabled: !_saving,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Please specify',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _error!,
                  style: TextStyle(
                    color: isDark
                        ? context.colors.statusError
                        : context.colors.statusError,
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: _saving ? null : _submit,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Continue'),
          ),
        ],
      ),
    );
  }
}
