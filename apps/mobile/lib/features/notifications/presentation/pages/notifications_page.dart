import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/api_error_messages.dart';
import '../../../../core/i18n/formatters.dart';
import '../../../../core/ui/state_views.dart';
import '../../domain/logic/notification_text.dart';
import '../providers/notifications_controller.dart';
import '../../domain/entities/notification_entities.dart';

/// Bandeja de avisos: todos o solo los no leídos, marcar una o todas como leídas, y al tocar abre
/// la orden relacionada.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) {
        ref.read(notificationsControllerProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open(AppNotification n) async {
    final view = describeNotification(n);
    await ref.read(notificationsControllerProvider.notifier).markRead(n);
    if (view.orderId != null && mounted) {
      context.push('/orders/${view.orderId}');
    }
  }

  Future<void> _markAll() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(notificationsControllerProvider.notifier).markAllRead();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Todas las notificaciones quedaron como leídas'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);
    final unread = ref.watch(unreadCountProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Avisos'),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: _markAll,
              child: const Text(
                'Marcar todas',
                style: TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Todas')),
                ButtonSegment(value: true, label: Text('No leídas')),
              ],
              selected: {state.unreadOnly},
              onSelectionChanged: (s) => controller.setUnreadOnly(s.first),
            ),
          ),
          Expanded(child: _body(state, controller)),
        ],
      ),
    );
  }

  Widget _body(NotificationsState state, NotificationsController controller) {
    if (state.isLoading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.items.isEmpty) {
      return ErrorView(
        title: 'No pudimos cargar las notificaciones.',
        message: apiErrorMessage(state.error!),
        onRetry: controller.refresh,
      );
    }
    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: controller.refresh,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: c.maxHeight,
              child: state.unreadOnly
                  ? const EmptyView(
                      title: 'Estás al día',
                      description: 'No tenés notificaciones sin leer.',
                    )
                  : const EmptyView(
                      title: 'No tenés notificaciones',
                      description: 'Cuando haya novedades (una orden asignada, un cambio de estado), aparecen acá.',
                    ),
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length + (state.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          if (i >= state.items.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final n = state.items[i];
          final v = describeNotification(n);
          return ListTile(
            key: ValueKey('notif-${n.id}'),
            tileColor: n.isUnread
                ? Theme.of(context).colorScheme.secondaryContainer
                      .withValues(alpha: 0.4)
                : null,
            leading: n.isUnread
                ? Icon(
                    Icons.circle,
                    size: 12,
                    color: Theme.of(context).colorScheme.primary,
                    semanticLabel: 'No leída',
                  )
                : const SizedBox(width: 12),
            title: Text(
              v.title,
              style: TextStyle(
                fontWeight: n.isUnread ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            subtitle: Text('${v.description}\n${formatDateTime(n.createdAt)}'),
            isThreeLine: true,
            onTap: () => _open(n),
          );
        },
      ),
    );
  }
}
