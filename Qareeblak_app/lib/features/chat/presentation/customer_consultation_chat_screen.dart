import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_session_provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/network/socket_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_smart_image.dart';
import '../data/chat_repository.dart';
import '../domain/chat_models.dart';
import 'chat_providers.dart';
import 'widgets/image_zoom_dialog.dart';
import 'widgets/quote_message_card.dart';

/// Customer-side real-time consultation & pharmacy chat screen/modal matching
/// `src/components/features/PharmacyChat.tsx`.
class CustomerConsultationChatScreen extends ConsumerStatefulWidget {
  const CustomerConsultationChatScreen({
    super.key,
    this.consultationId,
    this.providerId,
    this.providerName = 'المحادثة الآمنة',
    this.providerCategory,
    this.isCarService = false,
    this.openPrescriptionPicker = false,
    this.isModal = false,
  });

  final String? consultationId;
  final String? providerId;
  final String providerName;
  final String? providerCategory;
  final bool isCarService;
  final bool openPrescriptionPicker;
  final bool isModal;

  /// Opens as a tall mobile bottom sheet from Provider Storefront / Verticals.
  static Future<void> show(
    BuildContext context, {
    String? consultationId,
    required String providerId,
    required String providerName,
    String? providerCategory,
    bool isCarService = false,
    bool openPrescriptionPicker = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.93,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
          child: CustomerConsultationChatScreen(
            consultationId: consultationId,
            providerId: providerId,
            providerName: providerName,
            providerCategory: providerCategory,
            isCarService: isCarService,
            openPrescriptionPicker: openPrescriptionPicker,
            isModal: true,
          ),
        ),
      ),
    );
  }

  @override
  ConsumerState<CustomerConsultationChatScreen> createState() =>
      _CustomerConsultationChatScreenState();
}

class _CustomerConsultationChatScreenState
    extends ConsumerState<CustomerConsultationChatScreen> {
  late final ChatRoomController _controller;
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();

  XFile? _pickedImage;
  var _hasAutoOpenedPicker = false;
  var _lastMessageCount = 0;

  @override
  void initState() {
    super.initState();
    _controller = ChatRoomController(
      repository: ref.read(chatRepositoryProvider),
      socketService: ref.read(socketServiceProvider),
      session: ref.read(authSessionProvider),
      args: ChatRoomArgs(
        consultationId: widget.consultationId,
        providerId: widget.providerId,
        providerName: widget.providerName,
        providerCategory: widget.providerCategory,
        isProviderSide: false,
        isCarService: widget.isCarService,
      ),
    )..addListener(_onControllerChanged);

    _controller.init().then((_) {
      if (mounted &&
          widget.openPrescriptionPicker &&
          !_hasAutoOpenedPicker &&
          _controller.state.consultationId != null) {
        _hasAutoOpenedPicker = true;
        _pickImageSource();
      }
    });
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final count = _controller.state.messages.length;
    setState(() {});
    if (count > _lastMessageCount) {
      _lastMessageCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImageSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(LucideIcons.camera),
              title: const Text('التقاط صورة بالكاميرا'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(LucideIcons.image),
              title: const Text('اختيار من معرض الصور'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file != null && mounted) {
        setState(() => _pickedImage = file);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر الوصول إلى الكاميرا أو معرض الصور. يرجى التحقق من الأذونات.'),
          ),
        );
      }
    }
  }

  Future<void> _handleSend() async {
    final caption = _inputCtrl.text.trim();
    if (_pickedImage != null) {
      final image = _pickedImage!;
      setState(() => _pickedImage = null);
      _inputCtrl.clear();
      await _controller.sendImageMessage(
        filePath: image.path,
        fileName: image.name,
        caption: caption.isEmpty ? null : caption,
      );
      return;
    }

    if (caption.isEmpty) return;
    _inputCtrl.clear();
    await _controller.sendTextMessage(caption);
  }

  Future<void> _showAcceptQuoteConfirm(ChatMessageModel msg) async {
    final session = ref.read(authSessionProvider);
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AcceptQuoteConfirmSheet(initialPhone: session.phone ?? ''),
    );

    if (result != null && mounted) {
      await _controller.acceptQuote(
        quoteMessage: msg,
        addressArea: result['area'] ?? '',
        addressDetails: result['details'] ?? '',
        phone: result['phone'] ?? '',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final st = _controller.state;
    final headerTitle = st.consultation?.providerName?.isNotEmpty == true
        ? st.consultation!.providerName!
        : widget.providerName;
    final ready =
        st.consultationId != null && st.consultationId!.isNotEmpty && !st.isLoading;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          // Gradient Emerald Header
          Container(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.sm,
              widget.isModal ? AppSpacing.md : MediaQuery.of(context).padding.top + AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.centerStart,
                end: AlignmentDirectional.centerEnd,
                colors: [Color(0xFF059669), Color(0xFF0D9488)],
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'إغلاق الدردشة',
                  color: Colors.white,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(
                    widget.isModal ? LucideIcons.x : LucideIcons.arrowRight,
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        headerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: st.isOtherPartyOnline
                                  ? const Color(0xFF4ADE80)
                                  : Colors.white54,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            st.isOtherPartyOnline ? 'متصل الآن' : 'غير متصل',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 48),
              ],
            ),
          ),

          // Platform Guarantee Banner
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.1),
              border: Border(
                bottom: BorderSide(
                  color: AppColors.success.withValues(alpha: 0.25),
                ),
              ),
            ),
            child: Row(
              children: [
                const Text('🛡️', style: TextStyle(fontSize: 15)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'ضمان المنصة 14 يوماً يسري فور تأكيد الطلب داخل الشات',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.successDarkText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF059669),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                  child: const Text(
                    'محمية 100%',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Disintermediation / error warning banner
          if (st.warningMessage != null && st.warningMessage!.isNotEmpty)
            Material(
              color: AppColors.warningSoft,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.shieldAlert,
                      color: AppColors.warningDarkText,
                      size: 16,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        st.warningMessage!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.warningDarkText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _controller.clearWarning,
                      icon: const Icon(
                        LucideIcons.x,
                        size: 14,
                        color: AppColors.warningDarkText,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Messages List
          Expanded(
            child: _buildBody(context, st),
          ),

          // Selected Image Preview Bar
          if (_pickedImage != null)
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: qTheme.elevatedSurface,
                border: Border(top: BorderSide(color: qTheme.cardBorder)),
              ),
              child: Row(
                children: [
                  FutureBuilder(
                    future: _pickedImage!.readAsBytes(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const SizedBox(
                          width: 56,
                          height: 56,
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        child: Image.memory(
                          snapshot.data!,
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'صورة جاهزة للإرسال',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'يمكنك إضافة تعليق أو إرسالها مباشرة',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: qTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'إزالة الصورة',
                    onPressed: () => setState(() => _pickedImage = null),
                    icon: const Icon(LucideIcons.x, color: AppColors.error),
                  ),
                ],
              ),
            ),

          // Bottom Composer
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: theme.cardColor,
                border: Border(top: BorderSide(color: qTheme.cardBorder)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'إرفاق صورة الروشتة',
                    onPressed: ready && !st.isSending ? _pickImageSource : null,
                    icon: const Icon(LucideIcons.camera),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      enabled: ready,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onChanged: (_) => _controller.notifyTyping(),
                      onSubmitted: (_) => _handleSend(),
                      decoration: InputDecoration(
                        hintText: ready
                            ? 'اكتب رسالتك أو أرسل صورة الروشتة...'
                            : 'جاري بدء المحادثة...',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                    ),
                    onPressed: ready && !st.isSending ? _handleSend : null,
                    child: st.isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.send, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, ChatRoomState st) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    if (st.isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: AppSpacing.sm),
            Text('جاري تحميل المحادثة...'),
          ],
        ),
      );
    }

    if (st.errorMessage != null && st.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.circleAlert, color: AppColors.error, size: 38),
              const SizedBox(height: AppSpacing.sm),
              Text(st.errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.md),
              ElevatedButton(
                onPressed: _controller.init,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    if (st.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.success.withValues(alpha: 0.14),
                child: const Icon(
                  LucideIcons.send,
                  color: AppColors.successDarkText,
                  size: 28,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'مرحباً بك!',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'ابدأ محادثتك الآمنة مع مقدم الخدمة الآن',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: qTheme.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                'يمكنك إرسال صورة الروشتة أو السؤال عن الخدمات والأسعار',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: qTheme.textMuted,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final itemCount =
        st.messages.length + (st.hasMore ? 1 : 0) + (st.isOtherPartyTyping ? 1 : 0);

    return RefreshIndicator(
      onRefresh: () => _controller.loadMessages(reset: false),
      child: ListView.builder(
        controller: _scrollCtrl,
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          var cursor = index;
          if (st.hasMore) {
            if (cursor == 0) {
              return Center(
                child: TextButton.icon(
                  onPressed:
                      st.isLoadingMore ? null : _controller.loadOlderMessages,
                  icon: st.isLoadingMore
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.history, size: 15),
                  label: const Text('تحميل رسائل أقدم'),
                ),
              );
            }
            cursor--;
          }

          if (cursor >= st.messages.length) {
            // Typing indicator bubble
            return Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Container(
                margin: const EdgeInsets.only(top: AppSpacing.xs),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: theme.cardColor,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Text(
                  '${st.typingUserName ?? 'مقدم الخدمة'} يكتب...',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.successDarkText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }

          final msg = st.messages[cursor];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _buildMessageItem(context, msg, st.isAcceptingQuote),
          );
        },
      ),
    );
  }

  Widget _buildMessageItem(
    BuildContext context,
    ChatMessageModel msg,
    bool isAcceptingQuote,
  ) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    if (msg.isSystem) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          ),
          child: Text(
            msg.message ?? '',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.successDarkText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    final quote = msg.parsedQuote;
    if (quote != null) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: QuoteMessageCard(
          message: msg,
          quote: quote,
          isProviderView: false,
          isAccepting: isAcceptingQuote,
          onAccept: () => _showAcceptQuoteConfirm(msg),
        ),
      );
    }

    final mine = msg.isFromCustomer;
    return Align(
      alignment:
          mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 295),
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFF059669) : theme.cardColor,
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(AppSpacing.radiusLg),
            topEnd: const Radius.circular(AppSpacing.radiusLg),
            bottomStart: Radius.circular(mine ? 4 : AppSpacing.radiusLg),
            bottomEnd: Radius.circular(mine ? AppSpacing.radiusLg : 4),
          ),
          boxShadow: [
            if (!mine)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (msg.imageUrl != null && msg.imageUrl!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: GestureDetector(
                  onTap: () => ImageZoomDialog.show(
                    context,
                    imageUrl: msg.imageUrl!,
                    caption: msg.message,
                  ),
                  child: AppSmartImage(
                    imageUrl: msg.imageUrl,
                    height: 170,
                    width: 240,
                    fit: BoxFit.cover,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                ),
              ),
            if (msg.message != null && msg.message!.trim().isNotEmpty)
              Text(
                msg.message!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: mine ? Colors.white : theme.colorScheme.onSurface,
                ),
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  DateFormat('HH:mm').format(msg.createdAt.toLocal()),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: mine ? Colors.white70 : qTheme.textMuted,
                  ),
                ),
                if (mine) ...[
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.checkCheck,
                    size: 13,
                    color: msg.isRead
                        ? const Color(0xFF93C5FD)
                        : Colors.white70,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AcceptQuoteConfirmSheet extends StatefulWidget {
  const _AcceptQuoteConfirmSheet({required this.initialPhone});

  final String initialPhone;

  @override
  State<_AcceptQuoteConfirmSheet> createState() =>
      _AcceptQuoteConfirmSheetState();
}

class _AcceptQuoteConfirmSheetState extends State<_AcceptQuoteConfirmSheet> {
  late final TextEditingController _phoneCtrl;
  final _areaCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _phoneCtrl = TextEditingController(text: widget.initialPhone);
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _areaCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg + bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تأكيد قبول عرض السعر',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'يرجى مراجعة رقم الهاتف وإضافة عنوان التوصيل (اختياري) لإتمام الطلب.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'رقم الهاتف',
                prefixIcon: Icon(LucideIcons.phone, size: 18),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _areaCtrl,
              decoration: const InputDecoration(
                labelText: 'المنطقة / الحي (اختياري)',
                hintText: 'مثال: الحي الأول - أسيوط الجديدة',
                prefixIcon: Icon(LucideIcons.mapPin, size: 18),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _detailsCtrl,
              decoration: const InputDecoration(
                labelText: 'تفاصيل العنوان (اختياري)',
                hintText: 'رقم العمارة / الدور / الشقة',
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () {
                Navigator.of(context).pop<Map<String, String>>({
                  'area': _areaCtrl.text.trim(),
                  'details': _detailsCtrl.text.trim(),
                  'phone': _phoneCtrl.text.trim(),
                });
              },
              icon: const Icon(LucideIcons.circleCheck, size: 18),
              label: const Text(
                'تأكيد القبول وإنشاء الطلب',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
