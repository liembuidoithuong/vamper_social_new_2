import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme/app_colors.dart';

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  static const _supportEmail = 'support@vamper.com';

  static const _articles = [
    _HelpArticle(
      'I cannot sign in to my account',
      'Check that your email and password are correct. If you forgot your password, use the password reset option on the sign-in screen. Contact support if you still cannot access your account.',
    ),
    _HelpArticle(
      'How do I change my language?',
      'Open Profile, tap Settings, then choose Language under App. Your selection is saved and applied to supported screens.',
    ),
    _HelpArticle(
      'Where can I see or buy VPC coins?',
      'Your coin balance appears at the top of Profile. Open the coin shop to view available packages and payment methods. If a completed payment does not appear, contact support with your order details before trying to pay again.',
    ),
    _HelpArticle(
      'How do I send a gift in a Party?',
      'Open the Party room and choose a participant or tap Gift Host. Select a gift and confirm the purchase using your available VPC coins.',
    ),
    _HelpArticle(
      'How can I manage privacy and blocked users?',
      'Open Profile, then Settings. Privacy options and your blocked users list are available there.',
    ),
    _HelpArticle(
      'How do I report a problem or give feedback?',
      'Use Contact support below to email us. Include what happened, the steps to reproduce it, and any relevant order number. Do not include your password or payment card details.',
    ),
    _HelpArticle(
      'Can I play music in a Party?',
      'Party music sharing is currently available to the host on Android. It uses screen sharing, so review the confirmation before starting and share only audio you have permission to use.',
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_HelpArticle> get _filteredArticles {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return _articles;
    return _articles
        .where(
          (article) =>
              article.title.tr.toLowerCase().contains(query) ||
              article.answer.tr.toLowerCase().contains(query),
        )
        .toList();
  }

  Future<void> _contactSupport() async {
    final emailUri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      queryParameters: {
        'subject': 'Vamper support request'.tr,
        'body':
            ('Please describe the issue, what you expected to happen, and the steps to reproduce it.\n\n'
                    'If this is about a payment, include the order number. Do not include your password or full card details.')
                .tr,
      },
    );
    try {
      if (!await launchUrl(emailUri, mode: LaunchMode.externalApplication)) {
        throw StateError('No email app is available on this device.');
      }
    } catch (error) {
      debugPrint('Could not launch support email: $error');
      if (!mounted) return;
      Get.snackbar(
        'Could not open email'.tr,
        'Please email us at @email'.trParams({'email': _supportEmail}),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final articles = _filteredArticles;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Help & Support'.tr),
        centerTitle: true,
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.support_agent_rounded,
                  color: AppColors.primary,
                  size: 38,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'How can we help?'.tr,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Find answers or contact our support team.'.tr,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value),
            decoration: InputDecoration(
              hintText: 'Search help articles'.tr,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close),
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppColors.border),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Frequently asked questions'.tr,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          if (articles.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No help articles match your search.'.tr,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            )
          else
            ...articles.map(
              (article) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: AppColors.border),
                ),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  title: Text(
                    article.title.tr,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        article.answer.tr,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Still need help?'.tr,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Contact our support team by email.'.tr,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _contactSupport,
                    icon: const Icon(Icons.mail_outline),
                    label: Text('Contact support'.tr),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _supportEmail,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HelpArticle {
  final String title;
  final String answer;

  const _HelpArticle(this.title, this.answer);
}
