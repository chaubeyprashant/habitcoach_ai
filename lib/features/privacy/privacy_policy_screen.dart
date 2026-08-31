import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

/// The hosted copy of this policy.
///
/// Play requires a reachable URL for an app holding a sensitive permission,
/// and the page behind this link must be updated to match the text below —
/// it still describes the pre-pivot app.
const String kPrivacyPolicyUrl = 'https://chaubeyprashant.github.io/momentum_ai_privacy_policy/';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  Future<void> _openInBrowser() async {
    final uri = Uri.parse(kPrivacyPolicyUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        actions: [
          IconButton(
            icon: const Icon(Icons.open_in_browser),
            tooltip: 'Open in browser',
            onPressed: _openInBrowser,
          ),
        ],
      ),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          _buildHeader(context),
          const SizedBox(height: AppSpacing.lg),
          _buildSection(
            context,
            icon: Icons.phone_android,
            title: 'Screen Time and App Usage',
            body:
                'On Android, with the Usage access permission you grant in '
                'system Settings, Taper reads how long each app has been in '
                'the foreground. This is the core of what the app does.\n\n'
                'This per-app breakdown — which apps you open and for how '
                'long — stays on your device. It is never uploaded, never '
                'sent to an AI provider, and never shared with anyone.\n\n'
                'You can revoke Usage access at any time in Settings > Usage '
                'access. The app keeps working; you just log your time by '
                'hand instead.',
          ),
          _buildSection(
            context,
            icon: Icons.info_outline,
            title: 'What Else We Collect',
            body:
                'Alongside your screen time, Taper stores:\n'
                '• Your reduction plan (baseline, target, pace)\n'
                '• Your daily screen time totals\n'
                '• Why you said you want to cut back\n'
                '• Phone-free session records\n'
                '• XP, streaks, and achievements\n\n'
                'All of it is stored locally on your device first.',
          ),
          _buildSection(
            context,
            icon: Icons.cloud_outlined,
            title: 'What Syncs to the Cloud',
            body:
                'If you sign in, we back up your plan, your daily totals, '
                'your phone-free sessions, and your profile to Firebase so '
                'you can restore them on a new phone.\n\n'
                'Your per-app breakdown is deliberately excluded from that '
                'backup. Which apps you use never leaves your device.',
          ),
          _buildSection(
            context,
            icon: Icons.psychology_outlined,
            title: 'AI Coaching',
            body:
                'To word your daily coach note, we may send an AI provider '
                'your screen time numbers, your target, your streak, the '
                'reason you gave for cutting back, and the names of your top '
                'apps for that day.\n\n'
                'Your name, email, and account identifiers are never '
                'included. If AI is unavailable the app writes the same notes '
                'itself, on-device.',
          ),
          _buildSection(
            context,
            icon: Icons.analytics_outlined,
            title: 'Analytics and Crash Reporting',
            body:
                'We use Firebase Analytics and Crashlytics to understand '
                'aggregate feature usage and to fix crashes. This data is '
                'anonymised and does not include your screen time or the '
                'apps you use.',
          ),
          _buildSection(
            context,
            icon: Icons.share_outlined,
            title: 'Data Sharing',
            body:
                'We do not sell, trade, or rent your data. It is shared only '
                'with:\n'
                '• Google Firebase, for your account backup, crash reports, '
                'and anonymous analytics\n'
                '• An AI provider, for the coach-note text described above\n\n'
                'Nobody receives your per-app usage breakdown.',
          ),
          _buildSection(
            context,
            icon: Icons.lock_outline,
            title: 'Data Security',
            body:
                'Local data is stored in your app\'s private storage, which '
                'other apps cannot read. Data in transit is encrypted.',
          ),
          _buildSection(
            context,
            icon: Icons.timer_outlined,
            title: 'Data Retention',
            body:
                'Screen time history older than 180 days is deleted from '
                'your device automatically. Cloud backups keep the last 90 '
                'days of daily totals while your account is active. '
                'Anonymous analytics are retained temporarily, then deleted.',
          ),
          _buildSection(
            context,
            icon: Icons.delete_outline,
            title: 'Your Rights',
            body:
                'Settings > Data and privacy > Delete account and data '
                'permanently erases your account, your cloud backup, and '
                'everything stored on this device. There is no recovery.',
          ),
          _buildSection(
            context,
            icon: Icons.child_care_outlined,
            title: "Children's Privacy",
            body:
                'Taper is not intended for children under 13, and we do not '
                'knowingly collect data from them.',
          ),
          _buildSection(
            context,
            icon: Icons.update_outlined,
            title: 'Policy Updates',
            body:
                'We may update this policy. Significant changes will be '
                'announced in the app.',
          ),
          _buildSection(
            context,
            icon: Icons.mail_outline,
            title: 'Contact Us',
            body:
                'Questions about this policy? Email us at:\n\n'
                'habitcoach.ai.support@gmail.com',
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Last updated: August 2026',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.5),
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xxl),
          OutlinedButton.icon(
            onPressed: _openInBrowser,
            icon: const Icon(Icons.open_in_browser),
            label: const Text('View full policy online'),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.15),
            AppColors.secondary.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.privacy_tip_outlined,
              size: 36, color: AppColors.primary),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Taper Privacy Policy',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'We respect your privacy. Here is how we handle your data.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.7),
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String body,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: AppColors.primary, size: 20),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                body,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      height: 1.5,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.8),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
