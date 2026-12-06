import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';

/// Privacy Policy screen matching `src/app/privacy/page.tsx`.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalDocumentScaffold(
      title: 'سياسة الخصوصية',
      icon: LucideIcons.shieldCheck,
      intro:
          'نلتزم بحماية خصوصيتك. توضح هذه الصفحة كيف نجمع بياناتك ونستخدمها ونحميها عند استخدامك لمنصة قريبلك.',
      sections: [
        _LegalSection(
          heading: 'البيانات التي نجمعها',
          body:
              'قد نجمع معلومات مثل الاسم والبريد الإلكتروني ورقم الهاتف وبيانات الطلبات ومعلومات الموقع (عند الحاجة) لتحسين الخدمة.',
        ),
        _LegalSection(
          heading: 'استخدام البيانات',
          body:
              'نستخدم البيانات لتقديم الخدمة، ودعم العملاء، وتحسين تجربة المستخدم، وإرسال إشعارات مرتبطة بالطلبات فقط.',
        ),
        _LegalSection(
          heading: 'حماية البيانات',
          body:
              'نطبق إجراءات أمنية مناسبة لحماية بياناتك. ومع ذلك، لا يمكن ضمان الأمان بنسبة 100% على الإنترنت.',
        ),
        _LegalSection(
          heading: 'التواصل',
          body:
              'للاستفسارات المتعلقة بالخصوصية، تواصل معنا عبر البريد الظاهر في صفحة تواصل معنا.',
        ),
      ],
    );
  }
}

/// Terms of Use screen matching `src/app/terms/page.tsx`.
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _LegalDocumentScaffold(
      title: 'شروط الاستخدام',
      icon: LucideIcons.fileText,
      intro:
          'باستخدامك لمنصة قريبلك، فإنك توافق على الالتزام بهذه الشروط. نهدف لتوفير تجربة آمنة وعادلة لجميع المستخدمين.',
      sections: [
        _LegalSection(
          heading: 'دور المنصة',
          body:
              'قريبلك منصة وسيطة تربط العملاء بمقدمي الخدمات. جودة تنفيذ الخدمة ومسؤولياتها تقع على مقدم الخدمة.',
        ),
        _LegalSection(
          heading: 'الحساب والمسؤولية',
          body:
              'أنت مسؤول عن صحة البيانات في حسابك والحفاظ على سرية بيانات الدخول. يمنع إساءة استخدام المنصة أو محاولة اختراقها.',
        ),
        _LegalSection(
          heading: 'الإلغاء والنزاعات',
          body:
              'قد تطبق رسوم إلغاء في حالات معينة حسب نوع الخدمة والوقت. في حال النزاعات سنحاول المساعدة قدر الإمكان دون تحمل مسؤولية مباشرة عن التنفيذ.',
        ),
        _LegalSection(
          heading: 'التعديلات',
          body:
              'قد نقوم بتحديث هذه الشروط من وقت لآخر. استمرار استخدامك للمنصة يعني قبولك للتحديثات.',
        ),
      ],
    );
  }
}

class _LegalSection {
  const _LegalSection({required this.heading, required this.body});
  final String heading;
  final String body;
}

class _LegalDocumentScaffold extends StatelessWidget {
  const _LegalDocumentScaffold({
    required this.title,
    required this.icon,
    required this.intro,
    required this.sections,
  });

  final String title;
  final IconData icon;
  final String intro;
  final List<_LegalSection> sections;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'رجوع',
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          icon: const Icon(LucideIcons.arrowRight),
        ),
        title: Text(title),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
                  side: BorderSide(color: qTheme.cardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusSm,
                              ),
                            ),
                            child: Icon(
                              icon,
                              color: theme.colorScheme.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        intro,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: qTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      for (final section in sections) ...[
                        Text(
                          section.heading,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          section.body,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
