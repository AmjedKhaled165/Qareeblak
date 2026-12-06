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
import 'widgets/quote_builder_sheet.dart';
import 'widgets/quote_message_card.dart';

/// Reusable Provider-side real-time consultation chat screen & modal matching
/// `src/components/provider/ConsultationChat.tsx` (ready for Phase 4B Dashboard).
class ProviderConsultationChatScreen extends ConsumerStatefulWidget {
  const ProviderConsultationChatScreen({
    super.key,
    required this.consultationId,
    required this.customerName,
    this.customerPhone,
    this.providerId,
    this.providerName,
    this.providerCategory,
    this.isCarService = false,
    this.isModal = false,
  });

  final String consultationId;
  final String customerName;
  final String? customerPhone;
  final String? providerId;
  final String? providerName;
  final String? providerCategory;
  final bool isCarService;
  final bool isModal;

  static Future<void> show(
    BuildContext context, {
    required String consultationId,
    required String customerName,
    String? customerPhone,
    String? providerId,
    String? providerName,
    String? providerCategory,
    bool isCarService = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.94,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
          child: ProviderConsultationChatScreen(
            consultationId: consultationId,
            customerName: customerName,
            customerPhone: customerPhone,
            providerId: providerId,
            providerName: providerName,
            providerCategory: providerCategory,
            isCarService: isCarService,
            isModal: true,
          ),
        ),
      ),
    );
  }

  @override
  ConsumerState<ProviderConsultationChatScreen> createState() =>
      _ProviderConsultationChatScreenState();
}

class _ProviderConsultationChatScreenState
    extends ConsumerState<ProviderConsultationChatScreen> {
  late final ChatRoomController _controller;
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();
  var _lastCount = 0;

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
        customerName: widget.customerName,
        customerPhone: widget.customerPhone,
        providerName: widget.providerName,
        providerCategory: widget.providerCategory,
        isProviderSide: true,
        isCarService: widget.isCarService,
      ),
    )..addListener(_onChanged);

    _controller.init();
  }

  void _onChanged() {
    if (!mounted) return;
    final count = _controller.state.messages.length;
    setState(() {});
    if (count > _lastCount) {
      _lastCount = count;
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
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _openQuoteBuilder() async {
    final payload = await QuoteBuilderSheet.show(
      context,
      isCarService: widget.isCarService,
    );
    if (payload == null || !mounted) return;

    await _controller.sendQuote(
      items: payload.items,
      appointmentDate: payload.appointmentDate,
      appointmentTime: payload.appointmentTime,
      appointmentType: payload.appointmentType,
    );
  }

  Future<void> _pickAndSendImage() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null || !mounted) return;
      await _controller.sendImageMessage(
        filePath: file.path,
        fileName: file.name,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر فتح معرض الصور. يرجى التحقق من الأذونات.'),
          ),
        );
      }
    }
  }

  Future<void> _sendReply() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    _inputCtrl.clear();
    await _controller.sendTextMessage(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final st = _controller.state;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          // Header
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
                  tooltip: 'رجوع',
                  color: Colors.white,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(
                    widget.isModal ? LucideIcons.x : LucideIcons.arrowRight,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (widget.customerPhone != null &&
                          widget.customerPhone!.trim().isNotEmpty)
                        Text(
                          widget.customerPhone!,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: st.isSendingQuote ? null : _openQuoteBuilder,
                  icon: const Icon(LucideIcons.shoppingBag, size: 16),
                  label: const Text(
                    'عرض سعر',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),

          // Messages List
          Expanded(
            child: _buildMessagesList(context, st),
          ),

          // Composer Bar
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
                    tooltip: 'إنشاء عرض سعر',
                    onPressed: st.isSendingQuote ? null : _openQuoteBuilder,
                    icon: const Icon(
                      LucideIcons.shoppingBag,
                      color: AppColors.successDarkText,
                    ),
                  ),
                  IconButton(
                    tooltip: 'إرسال صورة',
                    onPressed: st.isSending ? null : _pickAndSendImage,
                    icon: const Icon(LucideIcons.camera),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onChanged: (_) => _controller.notifyTyping(),
                      onSubmitted: (_) => _sendReply(),
                      decoration: const InputDecoration(
                        hintText: 'اكتب ردك للعميل...',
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
                    onPressed: st.isSending ? null : _sendReply,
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

  Widget _buildMessagesList(BuildContext context, ChatRoomState st) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;

    if (st.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (st.messages.isEmpty) {
      return Center(
        child: Text(
          'لا توجد رسائل بعد',
          style: theme.textTheme.bodyMedium?.copyWith(color: qTheme.textMuted),
        ),
      );
    }

    final itemCount =
        st.messages.length + (st.hasMore ? 1 : 0) + (st.isOtherPartyTyping ? 1 : 0);

    return ListView.builder(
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
                icon: const Icon(LucideIcons.history, size: 15),
                label: const Text('تحميل رسائل أقدم'),
              ),
            );
          }
          cursor--;
        }

        if (cursor >= st.messages.length) {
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
                '${st.typingUserName ?? widget.customerName} يكتب...',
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
          child: _buildBubble(context, msg),
        );
      },
    );
  }

  Widget _buildBubble(BuildContext context, ChatMessageModel msg) {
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
        alignment: AlignmentDirectional.centerStart,
        child: QuoteMessageCard(
          message: msg,
          quote: quote,
          isProviderView: true,
        ),
      );
    }

    final mine = msg.isFromProvider;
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
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine && msg.senderName != null && msg.senderName!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  msg.senderName!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.successDarkText,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            if (msg.imageUrl != null && msg.imageUrl!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: GestureDetector(
                  onTap: () => ImageZoomDialog.show(
                    context,
                    imageUrl: msg.imageUrl!,
                    caption: '📷 صورة الروشتة من العميل',
                  ),
                  child: Stack(
                    children: [
                      AppSmartImage(
                        imageUrl: msg.imageUrl,
                        height: 185,
                        width: 245,
                        fit: BoxFit.cover,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      PositionedDirectional(
                        end: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                          ),
                          child: const Text(
                            '📷 صورة الروشتة',
                            style: TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ),
                      ),
                    ],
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
                    msg.isRead ? LucideIcons.checkCheck : LucideIcons.check,
                    size: 13,
                    color: Colors.white70,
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
