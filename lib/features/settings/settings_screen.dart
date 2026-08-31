import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/route_paths.dart';
import '../../core/errors/app_exception.dart';
import '../../core/extensions/context_extensions.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_provider.dart';
import '../../models/user_profile.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_providers.dart';
import '../../services/ai/gemini_config.dart';
import '../../services/firebase/firebase_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  bool _aiAvailable = false;
  String _aiModel = GeminiConfig.defaultModel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAiStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(trackingPermissionProvider);
    }
  }

  Future<void> _loadAiStatus() async {
    final configured = await GeminiConfig.isConfigured;
    final model = await GeminiConfig.getModel();
    if (!mounted) return;
    setState(() {
      _aiAvailable = configured;
      _aiModel = model;
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final nudges = ref.watch(nudgeSettingsProvider);
    final permissionAsync = ref.watch(trackingPermissionProvider);
    final repo = ref.watch(screenTimeRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _SectionHeader('Tracking'),
          if (repo.isAutoTrackingSupported)
            ListTile(
              leading: Icon(
                permissionAsync.valueOrNull == true
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: permissionAsync.valueOrNull == true
                    ? Colors.green
                    : Colors.orange,
              ),
              title: const Text('Usage access'),
              subtitle: Text(
                permissionAsync.valueOrNull == true
                    ? 'On — your screen time fills in automatically'
                    : 'Off — you will have to log your time by hand',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => repo.openTrackingSettings(),
            )
          else
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Automatic tracking'),
              subtitle: Text(
                'Not available on this platform. Log your time by hand on the '
                'Today screen.',
              ),
            ),

          const _SectionHeader('Nudges'),
          SwitchListTile(
            title: const Text('Warn me before I hit the target'),
            subtitle: Text('At ${nudges.warnAtPercent}% of the day\'s target'),
            value: nudges.warnEnabled,
            onChanged: (v) => ref
                .read(nudgeSettingsProvider.notifier)
                .save(nudges.copyWith(warnEnabled: v)),
          ),
          if (nudges.warnEnabled)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Slider(
                value: nudges.warnAtPercent.toDouble(),
                min: 50,
                max: 95,
                divisions: 9,
                label: '${nudges.warnAtPercent}%',
                onChanged: (v) => ref
                    .read(nudgeSettingsProvider.notifier)
                    .save(nudges.copyWith(warnAtPercent: v.round())),
              ),
            ),
          SwitchListTile(
            title: const Text('Tell me when I pass it'),
            value: nudges.limitReachedEnabled,
            onChanged: (v) => ref
                .read(nudgeSettingsProvider.notifier)
                .save(nudges.copyWith(limitReachedEnabled: v)),
          ),
          SwitchListTile(
            title: const Text('Evening recap'),
            subtitle: Text(
              'One summary at ${_hourLabel(nudges.recapHour)}',
            ),
            value: nudges.dailyRecapEnabled,
            onChanged: (v) => ref
                .read(nudgeSettingsProvider.notifier)
                .save(nudges.copyWith(dailyRecapEnabled: v)),
          ),
          if (nudges.dailyRecapEnabled)
            ListTile(
              title: const Text('Recap time'),
              trailing: Text(_hourLabel(nudges.recapHour)),
              onTap: () => _pickRecapHour(nudges.recapHour),
            ),

          const _SectionHeader('Coach'),
          ListTile(
            title: const Text('Tone'),
            subtitle: Text(profile?.coachTone.description ?? ''),
            trailing: Text(profile?.coachTone.label ?? ''),
            onTap: () => _pickTone(profile),
          ),
          ListTile(
            leading: Icon(
              _aiAvailable ? Icons.auto_awesome : Icons.cloud_off_outlined,
              color: _aiAvailable ? Colors.green : null,
            ),
            title: const Text('AI wording'),
            subtitle: Text(
              _aiAvailable
                  ? 'On — Gemini · $_aiModel'
                  : 'Off — using built-in wording. Everything still works.',
            ),
          ),

          const _SectionHeader('Appearance'),
          SwitchListTile(
            title: const Text('Dark mode'),
            value: themeMode == ThemeMode.dark,
            onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
          ),

          const _SectionHeader('Account'),
          if (FirebaseService.instance.isInitialized) ...[
            ListTile(
              leading: const Icon(Icons.email_outlined),
              title: const Text('Signed in as'),
              subtitle: Text(
                ref.watch(authServiceProvider).currentUser?.email ?? 'Unknown',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sign out'),
              onTap: _signOut,
            ),
          ],

          const _SectionHeader('Data and privacy'),
          ListTile(
            leading: const Icon(Icons.feedback_outlined),
            title: const Text('Send feedback'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(RoutePaths.feedback),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(RoutePaths.privacyPolicy),
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text(
              'Delete account and data',
              style: TextStyle(color: Colors.red),
            ),
            onTap: _confirmDelete,
          ),

          const _SectionHeader('About'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(AppConstants.appName),
            subtitle: Text(AppConstants.appTagline),
            trailing: Text(
              AppConstants.appVersion,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  String _hourLabel(int hour) {
    final suffix = hour < 12 ? 'am' : 'pm';
    final display = hour % 12 == 0 ? 12 : hour % 12;
    return '$display$suffix';
  }

  Future<void> _pickRecapHour(int current) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current, minute: 0),
    );
    if (picked == null) return;
    final nudges = ref.read(nudgeSettingsProvider);
    await ref
        .read(nudgeSettingsProvider.notifier)
        .save(nudges.copyWith(recapHour: picked.hour));
  }

  Future<void> _pickTone(UserProfile? profile) async {
    if (profile == null) return;

    final picked = await showModalBottomSheet<CoachTone>(
      context: context,
      builder: (context) => SafeArea(
        child: RadioGroup<CoachTone>(
          groupValue: profile.coachTone,
          onChanged: (v) => Navigator.of(context).pop(v),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AppSpacing.md),
              for (final tone in CoachTone.values)
                RadioListTile<CoachTone>(
                  value: tone,
                  title: Text(tone.label),
                  subtitle: Text(tone.description),
                ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
      ),
    );

    if (picked == null) return;
    await ref
        .read(userProfileProvider.notifier)
        .save(profile.copyWith(coachTone: picked));
    ref.invalidate(coachNoteProvider);
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your data is backed up to your account. Signing back in restores '
          'it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await ref.read(authControllerProvider.notifier).signOut();
    ref.invalidate(userProfileProvider);
    ref.invalidate(screenTimeProvider);

    if (mounted) context.go(RoutePaths.login);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete everything?'),
        content: Text(
          'This permanently deletes your account, your ${AppConstants.appName} '
          'history, and your plan. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      if (FirebaseService.instance.isInitialized) {
        await ref.read(authControllerProvider.notifier).deleteAccount();
      } else {
        await ref.read(authControllerProvider.notifier).signOut();
      }
      ref.invalidate(userProfileProvider);
      ref.invalidate(screenTimeProvider);
      if (mounted) context.go(RoutePaths.login);
    } catch (e) {
      if (!mounted) return;
      context.showSnackBar(
        e is AuthException
            ? e.message
            : 'Could not delete the account. Please try again.',
        isError: true,
      );
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Text(
        title,
        style: context.textTheme.labelLarge?.copyWith(
          color: context.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
