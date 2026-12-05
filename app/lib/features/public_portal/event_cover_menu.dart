// TODO Implement this library.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth_provider.dart';

/// Returns the address only when it is an absolute http(s) URL.
/// Anything else (empty, relative like `/media/x.jpg`, `assets/...`) is
/// ignored, so no image request is made and the designed placeholder shows.
Uri? validCoverUri(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  return uri;
}

bool _isMissingFunction(Object e) {
  final s = e.toString();
  return s.contains('PGRST202') ||
      s.contains('42883') ||
      s.contains('Could not find the function');
}

/// Who sees the "⋯" button.
///
/// Uses the optional SQL function
/// `can_manage_event_media(p_event_id uuid) returns boolean`.
/// Until that SQL is applied, every signed-in user sees the button and the
/// server (RLS) decides when saving. Signed-out visitors never see it.
final eventCoverEditableProvider = FutureProvider.family<bool, String>((
  ref,
  eventId,
) async {
  final session = ref.watch(authStateProvider).valueOrNull;
  if (session == null) return false;
  final client = ref.watch(supabaseClientProvider);
  try {
    final res = await client.rpc(
      'can_manage_event_media',
      params: {'p_event_id': eventId},
    );
    return res == true;
  } catch (e) {
    return _isMissingFunction(e);
  }
});

/// Small round "⋯" button laid over an event cover.
/// Menu: add / change / remove the image of the event.
class EventCoverMenuButton extends ConsumerWidget {
  const EventCoverMenuButton({
    super.key,
    required this.eventId,
    required this.eventTitle,
    required this.coverUrl,
    required this.onChanged,
  });

  final String eventId;
  final String eventTitle;
  final String? coverUrl;

  /// Called after a successful save, to refresh the events list.
  final VoidCallback onChanged;

  Future<void> _save(BuildContext context, WidgetRef ref, String? url) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final client = ref.read(supabaseClientProvider);
      try {
        await client.rpc(
          'set_event_cover_image',
          params: {'p_event_id': eventId, 'p_url': url},
        );
      } catch (e) {
        if (!_isMissingFunction(e)) rethrow;
        // SQL helper not applied yet: plain update, RLS decides.
        await client
            .from('events')
            .update({'cover_image_url': url})
            .eq('id', eventId)
            .select('id')
            .single();
      }
      onChanged();
      messenger.showSnackBar(
        SnackBar(
          content: Text(url == null ? 'Image retirée.' : 'Image enregistrée.'),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Enregistrement impossible : vous n’avez peut-être pas le droit '
            'de modifier cette manifestation.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editable = ref.watch(eventCoverEditableProvider(eventId)).valueOrNull;
    if (editable != true) return const SizedBox.shrink();
    final hasImage = validCoverUri(coverUrl) != null;

    return PopupMenuButton<String>(
      tooltip: 'Image de la manifestation',
      position: PopupMenuPosition.under,
      onSelected: (value) async {
        if (value == 'set') {
          final url = await showDialog<String>(
            context: context,
            builder: (_) =>
                _CoverUrlDialog(initial: coverUrl ?? '', title: eventTitle),
          );
          if (url == null || !context.mounted) return;
          await _save(context, ref, url);
        } else if (value == 'remove') {
          await _save(context, ref, null);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: 'set',
          child: Row(
            children: [
              Icon(
                hasImage
                    ? Icons.image_outlined
                    : Icons.add_photo_alternate_outlined,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(hasImage ? 'Changer l’image' : 'Ajouter une image'),
            ],
          ),
        ),
        if (hasImage)
          const PopupMenuItem<String>(
            value: 'remove',
            child: Row(
              children: [
                Icon(Icons.hide_image_outlined, size: 18),
                SizedBox(width: 10),
                Text('Retirer l’image'),
              ],
            ),
          ),
      ],
      child: Semantics(
        button: true,
        label: 'Options de l’image',
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0x99000000),
            border: Border.all(color: const Color(0x44FFFFFF)),
          ),
          child: const Icon(Icons.more_horiz, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _CoverUrlDialog extends StatefulWidget {
  const _CoverUrlDialog({required this.initial, required this.title});

  final String initial;
  final String title;

  @override
  State<_CoverUrlDialog> createState() => _CoverUrlDialogState();
}

class _CoverUrlDialogState extends State<_CoverUrlDialog> {
  late final TextEditingController _c = TextEditingController(
    text: validCoverUri(widget.initial) != null ? widget.initial : '',
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uri = validCoverUri(_c.text);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Image de la manifestation'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _c,
                autofocus: true,
                keyboardType: TextInputType.url,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Adresse de l’image (https://…)',
                  prefixIcon: const Icon(Icons.link),
                  helperText:
                      'Collez le lien public d’une image hébergée, par exemple '
                      'un fichier d’un bucket public Supabase Storage.',
                  helperMaxLines: 3,
                  errorText: _c.text.trim().isNotEmpty && uri == null
                      ? 'Adresse invalide : elle doit commencer par https://'
                      : null,
                ),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: uri == null
                      ? Container(
                          color: cs.onSurface.withValues(alpha: 0.08),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.image_outlined,
                            size: 40,
                            color: cs.onSurfaceVariant,
                          ),
                        )
                      : Image.network(
                          uri.toString(),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) => Container(
                            color: cs.onSurface.withValues(alpha: 0.08),
                            alignment: Alignment.center,
                            child: Text(
                              'Aperçu indisponible',
                              style: tt.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: uri == null
              ? null
              : () => Navigator.of(context).pop(uri.toString()),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
