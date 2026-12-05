import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show BlurStyle, FontFeature, ImageFilter, MaskFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth_provider.dart';
import '../../core/design_tokens.g.dart';
import '../../core/env.dart';
import '../../core/formatters.dart';
import '../../core/strings_fr.dart';
import '../../core/brand_logo.dart';
import '../../core/theme_controller.dart';
import '../../shared/error_view.dart';
import '../../shared/status_chip.dart';

// ---------------------------------------------------------------------------
// Data (unchanged: other files may rely on these names)
// ---------------------------------------------------------------------------

class PublicEventSummary {
  const PublicEventSummary({
    required this.id,
    required this.slug,
    required this.titleFr,
    this.titleEn = '',
    required this.eventTypeFr,
    required this.institutionName,
    required this.venue,
    required this.startsAt,
    required this.endsAt,
    required this.callStatus,
    required this.registrationStatus,
    required this.phase,
    required this.hasCallForPapers,
    this.coverImageUrl,
    this.disciplineFr = '',
    this.eventTypeCode = '',
    this.objectives = '',
  });

  final String id;
  final String slug;
  final String titleFr;
  final String titleEn;
  final String eventTypeFr;
  final String institutionName;
  final String venue;
  final DateTime startsAt;
  final DateTime endsAt;
  final String callStatus;
  final String registrationStatus;
  final String phase;
  final bool hasCallForPapers;
  final String? coverImageUrl;
  final String disciplineFr;
  final String eventTypeCode;
  final String objectives;

  factory PublicEventSummary.fromMap(Map<String, dynamic> map) {
    return PublicEventSummary(
      id: map['id'] as String,
      slug: map['slug'] as String,
      titleFr: map['title_fr'] as String,
      titleEn: map['title_en'] as String? ?? '',
      eventTypeFr: map['event_type_fr'] as String? ?? '',
      institutionName: map['institution_name'] as String? ?? '',
      venue: map['venue'] as String? ?? '',
      startsAt: DateTime.parse(map['starts_at'] as String),
      endsAt: DateTime.parse(map['ends_at'] as String),
      callStatus: map['call_status'] as String? ?? 'not_open',
      registrationStatus: map['registration_status'] as String? ?? 'not_open',
      phase: map['phase'] as String? ?? 'upcoming',
      hasCallForPapers: map['has_call_for_papers'] as bool? ?? false,
      coverImageUrl: map['cover_image_url'] as String?,
      disciplineFr: map['discipline_fr'] as String? ?? '',
      eventTypeCode: map['event_type_code'] as String? ?? '',
      objectives: map['objectives'] as String? ?? '',
    );
  }
}

class PublicEventPopularity {
  const PublicEventPopularity({
    required this.eventId,
    required this.paidRegistrationCount,
    required this.acceptedSubmissionCount,
  });

  final String eventId;
  final int paidRegistrationCount;
  final int acceptedSubmissionCount;

  factory PublicEventPopularity.fromMap(Map<String, dynamic> map) {
    return PublicEventPopularity(
      eventId: map['event_id'] as String,
      paidRegistrationCount:
          (map['paid_registration_count'] as num?)?.toInt() ?? 0,
      acceptedSubmissionCount:
          (map['accepted_submission_count'] as num?)?.toInt() ?? 0,
    );
  }
}

final publicEventsFeedProvider = FutureProvider<List<PublicEventSummary>>((
  ref,
) async {
  final client = ref.watch(supabaseClientProvider);
  final res = await client
      .from('v_public_events')
      .select(
        'id, slug, title_fr, title_en, event_type_code, event_type_fr, discipline_fr, '
        'institution_name, venue, objectives, '
        'starts_at, ends_at, call_status, registration_status, phase, '
        'has_call_for_papers, cover_image_url',
      )
      .order('starts_at');
  final rows = res as List<dynamic>;
  return rows
      .map(
        (e) => PublicEventSummary.fromMap(Map<String, dynamic>.from(e as Map)),
      )
      .toList(growable: false);
});

final publicEventPopularityProvider =
    FutureProvider<List<PublicEventPopularity>>((ref) async {
      final client = ref.watch(supabaseClientProvider);
      final rows = await client
          .from('v_public_event_popularity')
          .select(
            'event_id, paid_registration_count, accepted_submission_count',
          );
      return (rows as List<dynamic>)
          .map(
            (row) => PublicEventPopularity.fromMap(
              Map<String, dynamic>.from(row as Map),
            ),
          )
          .toList(growable: false);
    });

final publicSearchQueryProvider = StateProvider<String>((ref) => '');
final publicTypeFilterProvider = StateProvider<String>((ref) => '');
final publicDisciplineFilterProvider = StateProvider<String>((ref) => '');
final publicPeriodFilterProvider = StateProvider<String>((ref) => 'toutes');
final publicYearFilterProvider = StateProvider<int?>((ref) => null);

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

// TODO(tokens): move to design/tokens.json as `accent` (kit value #E6F76A).
const Color _accent = Color(0xFFE6F76A);
const Color _onAccent = Color(0xFF07150F);

/// Anchor used by the hero buttons to scroll to the search and the events.
final GlobalKey _eventsAnchor = GlobalKey(debugLabel: 'portal-events-anchor');

void _scrollToEvents(BuildContext context) {
  final ctx = _eventsAnchor.currentContext;
  if (ctx == null) return;
  Scrollable.ensureVisible(
    ctx,
    alignment: 0.12,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 700),
    curve: Curves.easeInOutCubic,
  );
}

extension _Ctx on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}

BoxDecoration _glass(
  BuildContext c, {
  double radius = 24,
  bool glow = false,
  bool active = false,
}) {
  final cs = c.cs;
  final dark = c.isDark;
  return BoxDecoration(
    color: dark
        ? cs.surface.withValues(alpha: 0.62)
        : cs.surface.withValues(alpha: 0.9),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: active
          ? cs.primary.withValues(alpha: 0.9)
          : cs.outlineVariant.withValues(alpha: dark ? 0.75 : 1),
    ),
    boxShadow: glow
        ? [
            BoxShadow(
              color: cs.primary.withValues(alpha: dark ? 0.28 : 0.16),
              blurRadius: 44,
              spreadRadius: -10,
              offset: const Offset(0, 18),
            ),
          ]
        : null,
  );
}

String _two(int v) => v.toString().padLeft(2, '0');
String _hm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

String _dateRange(PublicEventSummary e) {
  final s = e.startsAt.toLocal();
  final en = e.endsAt.toLocal();
  final hasTime = !(s.hour == 0 && s.minute == 0 && en.hour == 0 && en.minute == 0);
  final sameDay = s.year == en.year && s.month == en.month && s.day == en.day;
  final sd = AppFormatters.formatDate(s);
  final ed = AppFormatters.formatDate(en);
  if (!hasTime) return sameDay ? sd : '$sd — $ed';
  if (sameDay) return '$sd · ${_hm(s)} – ${_hm(en)}';
  return '$sd · ${_hm(s)} — $ed · ${_hm(en)}';
}

/// Real countdown computed from the dates (never invented).
String _countdown(PublicEventSummary e, DateTime now) {
  if (e.phase == 'ended' || e.endsAt.isBefore(now)) return 'Terminée';
  if (!e.startsAt.isAfter(now)) return 'En cours';
  final s = e.startsAt.toLocal();
  final days = DateTime(s.year, s.month, s.day)
      .difference(DateTime(now.year, now.month, now.day))
      .inDays;
  if (days <= 0) return 'Aujourd’hui';
  if (days == 1) return 'Demain';
  return 'Dans $days jours';
}

bool _isEnded(PublicEventSummary e, DateTime now) =>
    e.phase == 'ended' || e.endsAt.isBefore(now);

bool _isLive(PublicEventSummary e, DateTime now) =>
    !_isEnded(e, now) && !e.startsAt.isAfter(now);

String _foldSearchText(String input) {
  final lower = input.toLowerCase();
  final buf = StringBuffer();
  for (final code in lower.runes) {
    switch (code) {
      case 0x00E0 || 0x00E1 || 0x00E2 || 0x00E3 || 0x00E4 || 0x00E5:
        buf.write('a');
      case 0x00E7:
        buf.write('c');
      case 0x00E8 || 0x00E9 || 0x00EA || 0x00EB:
        buf.write('e');
      case 0x00EC || 0x00ED || 0x00EE || 0x00EF:
        buf.write('i');
      case 0x00F1:
        buf.write('n');
      case 0x00F2 || 0x00F3 || 0x00F4 || 0x00F5 || 0x00F6:
        buf.write('o');
      case 0x00F9 || 0x00FA || 0x00FB || 0x00FC:
        buf.write('u');
      case 0x00FD || 0x00FF:
        buf.write('y');
      case 0x0153:
        buf.write('oe');
      case 0x00E6:
        buf.write('ae');
      case 0x2018 || 0x2019:
        buf.write("'");
      default:
        buf.writeCharCode(code);
    }
  }
  return buf.toString();
}

/// Filters a public event according to search text, type, discipline, year, and period.
bool matchesPublicEventFilter(
  PublicEventSummary e, {
  required String query,
  required String typeFilter,
  required String disciplineFilter,
  required String periodFilter,
  required int? yearFilter,
  required DateTime now,
}) {
  final trimmedQuery = _foldSearchText(query.trim());
  if (trimmedQuery.isNotEmpty) {
    final haystack = _foldSearchText(
      '${e.titleFr} ${e.titleEn} ${e.institutionName} ${e.venue} '
      '${e.eventTypeFr} ${e.disciplineFr} ${e.objectives} ${e.slug}',
    );
    final tokens = trimmedQuery.split(RegExp(r'\s+'));
    for (final token in tokens) {
      if (token.isNotEmpty && !haystack.contains(token)) return false;
    }
  }
  if (typeFilter.isNotEmpty && e.eventTypeFr != typeFilter) return false;
  if (disciplineFilter.isNotEmpty && e.disciplineFr != disciplineFilter) {
    return false;
  }
  if (yearFilter != null && e.startsAt.toLocal().year != yearFilter) {
    return false;
  }
  final ended = _isEnded(e, now);
  final started = !e.startsAt.isAfter(now);
  switch (periodFilter) {
    case 'a_venir':
      return !ended && e.startsAt.isAfter(now);
    case 'en_cours':
      return !ended && started;
    case 'passees':
      return ended;
    default:
      return true;
  }
}

/// All navigation of the portal in one place.
abstract final class _PortalNav {
  static String _base(String b) =>
      b.endsWith('/') ? b.substring(0, b.length - 1) : b;

  static Future<void> openPage(BuildContext context, String url) async {
    var uri = Uri.parse(url);
    if (!uri.hasScheme) uri = Uri.base.resolveUri(uri);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(uri, webOnlyWindowName: '_self');
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Impossible d’ouvrir cette page pour le moment.'),
        ),
      );
    }
  }

  static void details(
    BuildContext context,
    String base,
    PublicEventSummary ev,
  ) {
    openPage(
      context,
      '${_base(base)}/web-public/event.html?slug=${Uri.encodeComponent(ev.slug)}',
    );
  }

  static void participate(
    BuildContext context, {
    required String base,
    required PublicEventSummary ev,
    required bool signedIn,
  }) {
    final slug = Uri.encodeComponent(ev.slug);
    if (signedIn) {
      openPage(context, '${_base(base)}/web-public/register.html?slug=$slug');
    } else {
      context.go(
        '/login?next=${Uri.encodeComponent('/registration?slug=$slug')}',
      );
    }
  }

  static void submit(
    BuildContext context, {
    required PublicEventSummary ev,
    required bool signedIn,
  }) {
    final target = '/submissions/new?slug=${Uri.encodeComponent(ev.slug)}';
    if (signedIn) {
      context.go(target);
    } else {
      context.go('/login?next=${Uri.encodeComponent(target)}');
    }
  }
}

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

class PublicPortalScreen extends ConsumerWidget {
  const PublicPortalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authStateProvider).valueOrNull;
    final feedAsync = ref.watch(publicEventsFeedProvider);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _AuroraBackground()),
          CustomScrollView(
            slivers: [
              _PortalHeader(signedIn: session != null),
              SliverToBoxAdapter(
                child: feedAsync.when(
                  loading: () => const _PortalSkeleton(),
                  error: (err, _) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: ErrorView(
                      message: Env.supabaseAnonKey.isEmpty
                          ? 'Configuration manquante : lancez avec --dart-define-from-file=../.env.hosted'
                          : err.toString(),
                      onRetry: () => ref.invalidate(publicEventsFeedProvider),
                    ),
                  ),
                  data: (events) => _PortalBody(
                    events: events,
                    signedIn: session != null,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Background: slow emerald aurora (static when reduced motion is requested)
// ---------------------------------------------------------------------------

class _AuroraBackground extends StatefulWidget {
  const _AuroraBackground();

  @override
  State<_AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<_AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 34),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _blob(Alignment a, double size, Color color) {
    return Align(
      alignment: a,
      child: IgnorePointer(
        child: SizedBox(
          width: size,
          height: size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [color, color.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final dark = context.isDark;
    final base = Theme.of(context).scaffoldBackgroundColor;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value * 2 * math.pi;
          return Stack(
            children: [
              ColoredBox(color: base, child: const SizedBox.expand()),
              _blob(
                Alignment(-0.85 + 0.12 * math.sin(t), -0.95 + 0.08 * math.cos(t)),
                760,
                cs.primary.withValues(alpha: dark ? 0.34 : 0.16),
              ),
              _blob(
                Alignment(0.95 + 0.08 * math.cos(t), -0.55 + 0.1 * math.sin(t)),
                620,
                cs.tertiary.withValues(alpha: dark ? 0.2 : 0.1),
              ),
              _blob(
                Alignment(0.1 + 0.2 * math.sin(t * 0.7), 1.1),
                700,
                _accent.withValues(alpha: dark ? 0.07 : 0.12),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header (glass). Signed out: verify link, theme, sign in.
// Signed in: bell, "Mon espace", account menu. Nothing else.
// ---------------------------------------------------------------------------

class _PortalHeader extends ConsumerWidget {
  const _PortalHeader({required this.signedIn});

  final bool signedIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = context.cs;
    final dark = context.isDark;
    final compact = MediaQuery.sizeOf(context).width < 760;
    final brightness = Theme.of(context).brightness;

    return SliverAppBar(
      pinned: true,
      toolbarHeight: 70,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 16,
      flexibleSpace: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .scaffoldBackgroundColor
                  .withValues(alpha: dark ? 0.55 : 0.72),
              border: Border(
                bottom: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
            ),
          ),
        ),
      ),
      title: Semantics(
        label: 'U.events, accueil',
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.go('/public'),
          child: SizedBox(
            width: compact ? 96 : 180,
            height: 38,
            child: const BrandLogo(height: 38),
          ),
        ),
      ),
      actions: [
        if (compact)
          IconButton(
            tooltip: 'Vérifier une attestation',
            onPressed: () => context.go('/verify'),
            icon: const Icon(Icons.verified_outlined),
          )
        else
          TextButton.icon(
            onPressed: () => context.go('/verify'),
            icon: const Icon(Icons.verified_outlined),
            label: const Text('Vérifier une attestation'),
          ),
        IconButton(
          tooltip: 'Changer le thème',
          onPressed: () =>
              ref.read(themeModeProvider.notifier).toggle(brightness),
          icon: Icon(
            dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
        const SizedBox(width: 4),
        if (!signedIn)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: compact
                ? IconButton.filled(
                    tooltip: StringsFr.signInButton,
                    onPressed: () => context.go('/login'),
                    icon: const Icon(Icons.login),
                  )
                : FilledButton.icon(
                    onPressed: () => context.go('/login'),
                    icon: const Icon(Icons.login, size: 18),
                    label: const Text(StringsFr.signInButton),
                  ),
          )
        else ...[
          // Integration point: show a dot only when the real unread count > 0
          // (use the existing notifications provider). No fake badge.
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.go('/notifications'),
            icon: const Icon(Icons.notifications_outlined),
          ),
          if (compact)
            IconButton.filled(
              tooltip: 'Mon espace',
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.dashboard_outlined),
            )
          else
            FilledButton.icon(
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.dashboard_outlined, size: 18),
              label: const Text('Mon espace'),
            ),
          PopupMenuButton<String>(
            tooltip: 'Compte',
            position: PopupMenuPosition.under,
            onSelected: (value) async {
              switch (value) {
                case 'space':
                  context.go('/');
                case 'notifications':
                  context.go('/notifications');
                case 'logout':
                  await ref.read(authRepositoryProvider).signOut();
                  if (context.mounted) context.go('/public');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'space', child: Text('Mon espace')),
              PopupMenuItem(
                value: 'notifications',
                child: Text('Notifications'),
              ),
              PopupMenuDivider(),
              PopupMenuItem(value: 'logout', child: Text('Se déconnecter')),
            ],
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.primary, width: 2),
                ),
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: cs.primaryContainer,
                  child: Icon(
                    Icons.person_outline,
                    size: 18,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Body
// ---------------------------------------------------------------------------

class _PortalBody extends ConsumerWidget {
  const _PortalBody({required this.events, required this.signedIn});

  final List<PublicEventSummary> events;
  final bool signedIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = Env.effectivePublicBaseUrl;
    final popularityAsync = ref.watch(publicEventPopularityProvider);
    final popularityById = {
      for (final p
          in popularityAsync.valueOrNull ?? const <PublicEventPopularity>[])
        p.eventId: p,
    };
    final query = ref.watch(publicSearchQueryProvider);
    final typeFilter = ref.watch(publicTypeFilterProvider);
    final disciplineFilter = ref.watch(publicDisciplineFilterProvider);
    final periodFilter = ref.watch(publicPeriodFilterProvider);
    final yearFilter = ref.watch(publicYearFilterProvider);
    final now = DateTime.now();

    final searchable = events
        .where(
          (e) => matchesPublicEventFilter(
            e,
            query: query,
            typeFilter: typeFilter,
            disciplineFilter: disciplineFilter,
            periodFilter: periodFilter,
            yearFilter: yearFilter,
            now: now,
          ),
        )
        .toList(growable: false);
    final showUpcoming = periodFilter != 'passees';
    final showPast = periodFilter == 'toutes' || periodFilter == 'passees';
    final upcoming = showUpcoming
        ? searchable.where((e) => !_isEnded(e, now)).toList(growable: false)
        : const <PublicEventSummary>[];
    final past = showPast
        ? searchable.where((e) => _isEnded(e, now)).toList(growable: false)
        : const <PublicEventSummary>[];

    int score(PublicEventSummary e) {
      final p = popularityById[e.id];
      if (p == null) return 0;
      return p.paidRegistrationCount * 2 + p.acceptedSubmissionCount;
    }

    final popular = upcoming.where((e) => score(e) > 0).toList()
      ..sort((a, b) => score(b).compareTo(score(a)));
    final popularTop = popular.take(5).toList(growable: false);
    final popularIds = popularTop.take(3).map((e) => e.id).toSet();

    final types = events
        .map((e) => e.eventTypeFr)
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final disciplines = events
        .map((e) => e.disciplineFr)
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final years = events.map((e) => e.startsAt.toLocal().year).toSet().toList()
      ..sort();

    final hasFilters = query.isNotEmpty ||
        typeFilter.isNotEmpty ||
        disciplineFilter.isNotEmpty ||
        periodFilter != 'toutes' ||
        yearFilter != null;

    void resetFilters() {
      ref.read(publicSearchQueryProvider.notifier).state = '';
      ref.read(publicTypeFilterProvider.notifier).state = '';
      ref.read(publicDisciplineFilterProvider.notifier).state = '';
      ref.read(publicPeriodFilterProvider.notifier).state = 'toutes';
      ref.read(publicYearFilterProvider.notifier).state = null;
    }

    final upcomingCount = events.where((e) => !_isEnded(e, now)).length;
    final institutionCount = events
        .map((e) => e.institutionName)
        .where((e) => e.isNotEmpty)
        .toSet()
        .length;

    final nothingAtAll = upcoming.isEmpty && past.isEmpty;
    final showcase = events
        .where((e) => !_isEnded(e, now))
        .take(3)
        .toList(growable: false);

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 28, 16, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: DesignTokens.contentPublic),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Reveal(
                child: _Hero(
                  upcoming: upcomingCount,
                  disciplines: disciplines.length,
                  institutions: institutionCount,
                  showcase: showcase,
                  publicBase: base,
                ),
              ),
              const SizedBox(height: 36),
              _Reveal(
                delayMs: 150,
                child: _Marquee(types: types, disciplines: disciplines),
              ),
              const SizedBox(height: 28),
              _Reveal(
                delayMs: 120,
                child: KeyedSubtree(
                  key: _eventsAnchor,
                  child: _SearchAndFilters(
                  types: types,
                  disciplines: disciplines,
                  years: years,
                  typeFilter: typeFilter,
                  disciplineFilter: disciplineFilter,
                  periodFilter: periodFilter,
                  yearFilter: yearFilter,
                  hasFilters: hasFilters,
                  resultCount: searchable.length,
                  onReset: resetFilters,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              if (nothingAtAll)
                _EmptyPanel(
                  icon: Icons.travel_explore,
                  title: hasFilters
                      ? 'Aucune manifestation ne correspond'
                      : 'Aucune manifestation publiée pour le moment',
                  message: hasFilters
                      ? 'Essayez d’élargir votre recherche ou de retirer un filtre.'
                      : StringsFr.publicUpcomingEmpty,
                  actionLabel: hasFilters ? 'Réinitialiser les filtres' : null,
                  onAction: hasFilters ? resetFilters : null,
                ),
              if (showUpcoming &&
                  upcoming.isEmpty &&
                  !nothingAtAll &&
                  (periodFilter != 'toutes' || !hasFilters))
                _EmptyPanel(
                  icon: Icons.event_busy_outlined,
                  title: periodFilter == 'en_cours'
                      ? 'Aucune manifestation en cours'
                      : 'Aucune manifestation à venir',
                  message: StringsFr.publicUpcomingEmpty,
                ),
              if (showUpcoming && upcoming.isNotEmpty)
                _Reveal(
                  delayMs: 200,
                  child: _EventCarousel(
                    title: periodFilter == 'en_cours'
                        ? 'Manifestations en cours'
                        : 'Manifestations à venir',
                    events: upcoming,
                    publicBase: base,
                    signedIn: signedIn,
                    popularityById: popularityById,
                    popularIds: popularIds,
                  ),
                ),
              if (popularTop.isNotEmpty) ...[
                const SizedBox(height: 44),
                _Reveal(
                  child: _EventCarousel(
                    title: 'Les plus populaires',
                    events: popularTop,
                    publicBase: base,
                    signedIn: signedIn,
                    popularityById: popularityById,
                    popularIds: popularIds,
                  ),
                ),
              ],
              if (showPast && past.isNotEmpty) ...[
                const SizedBox(height: 48),
                _Reveal(
                  child: _PastSection(
                    title: StringsFr.publicPastHeading,
                    events: past,
                    publicBase: base,
                  ),
                ),
              ],
              const SizedBox(height: 64),
              const _Reveal(child: _FeaturesSection()),
              const SizedBox(height: 64),
              const _Footer(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Hero
// ---------------------------------------------------------------------------

class _Hero extends StatelessWidget {
  const _Hero({
    required this.upcoming,
    required this.disciplines,
    required this.institutions,
    required this.showcase,
    required this.publicBase,
  });

  final int upcoming;
  final int disciplines;
  final int institutions;
  final List<PublicEventSummary> showcase;
  final String publicBase;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 1000;
    final text = _HeroText(
      upcoming: upcoming,
      disciplines: disciplines,
      institutions: institutions,
      wide: wide,
      width: width,
    );
    if (!wide) return text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: 11, child: text),
        const SizedBox(width: 24),
        Expanded(
          flex: 9,
          child: _HeroVisual(events: showcase, publicBase: publicBase),
        ),
      ],
    );
  }
}

class _HeroText extends StatelessWidget {
  const _HeroText({
    required this.upcoming,
    required this.disciplines,
    required this.institutions,
    required this.wide,
    required this.width,
  });

  final int upcoming;
  final int disciplines;
  final int institutions;
  final bool wide;
  final double width;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final dark = context.isDark;
    final titleSize = width < 600 ? 34.0 : (width < 1000 ? 46.0 : 58.0);
    final align = wide ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = wide ? TextAlign.start : TextAlign.center;
    final wrapAlign = wide ? WrapAlignment.start : WrapAlignment.center;
    final gradient = LinearGradient(
      colors: [cs.primary, dark ? _accent : cs.tertiary],
    );
    final buttonPadding = const EdgeInsets.symmetric(horizontal: 26, vertical: 18);

    return Column(
      crossAxisAlignment: align,
      children: [
        Container(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 18, 8),
          decoration: _glass(context, radius: 999),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _PulseDot(),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'PORTAIL UNIVERSITAIRE',
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.labelMedium?.copyWith(
                    letterSpacing: 2.2,
                    fontWeight: FontWeight.w800,
                    color: dark ? _accent : cs.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Portail des '),
              TextSpan(
                text: 'manifestations',
                style: TextStyle(
                  foreground: Paint()
                    ..shader = gradient.createShader(
                      const Rect.fromLTWH(0, 0, 520, 90),
                    ),
                ),
              ),
              const TextSpan(text: ' scientifiques'),
            ],
          ),
          textAlign: textAlign,
          style: context.tt.displaySmall?.copyWith(
            fontSize: titleSize,
            height: 1.06,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.2,
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
            'Plateforme universitaire de gestion des manifestations : '
            'découvrez, participez, soumettez vos travaux et obtenez vos attestations.',
            textAlign: textAlign,
            style: context.tt.titleMedium?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          alignment: wrapAlign,
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(padding: buttonPadding),
              onPressed: () => _scrollToEvents(context),
              icon: const Icon(Icons.arrow_downward, size: 18),
              label: const Text('Explorer les manifestations'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: buttonPadding),
              onPressed: () => context.go('/verify'),
              icon: const Icon(Icons.verified_outlined, size: 18),
              label: const Text('Vérifier une attestation'),
            ),
          ],
        ),
        const SizedBox(height: 30),
        Wrap(
          alignment: wrapAlign,
          spacing: 12,
          runSpacing: 12,
          children: [
            _StatPill(
              icon: Icons.event_available_outlined,
              value: upcoming,
              label: upcoming > 1 ? 'manifestations à venir' : 'manifestation à venir',
            ),
            _StatPill(
              icon: Icons.category_outlined,
              value: disciplines,
              label: disciplines > 1 ? 'spécialités' : 'spécialité',
            ),
            _StatPill(
              icon: Icons.account_balance_outlined,
              value: institutions,
              label: institutions > 1 ? 'entités organisatrices' : 'entité organisatrice',
            ),
          ],
        ),
      ],
    );
  }
}

class _Pose {
  const _Pose(this.dx, this.dy, this.rot, this.scale, this.phase);

  final double dx;
  final double dy;
  final double rot;
  final double scale;
  final double phase;
}

const List<_Pose> _poses = [
  _Pose(0, 10, -0.035, 1.0, 0.0),
  _Pose(78, -150, 0.07, 0.9, 1.7),
  _Pose(-70, 160, -0.09, 0.86, 3.1),
];

/// Signature visual: the next real events float over slow orbit rings.
class _HeroVisual extends StatefulWidget {
  const _HeroVisual({required this.events, required this.publicBase});

  final List<PublicEventSummary> events;
  final String publicBase;

  @override
  State<_HeroVisual> createState() => _HeroVisualState();
}

class _HeroVisualState extends State<_HeroVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final n = math.min(widget.events.length, _poses.length);
    return SizedBox(
      height: 600,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value * 2 * math.pi;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _OrbitPainter(
                    t,
                    cs.primary,
                    context.isDark ? _accent : cs.primary,
                  ),
                ),
              ),
              if (n == 0)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(34),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: cs.primary.withValues(alpha: 0.16),
                      boxShadow: [
                        BoxShadow(
                          color: cs.primary.withValues(alpha: 0.4),
                          blurRadius: 80,
                          spreadRadius: -4,
                        ),
                      ],
                    ),
                    child: Icon(Icons.school_outlined, size: 72, color: cs.primary),
                  ),
                )
              else
                for (var i = n - 1; i >= 0; i--)
                  Transform.translate(
                    offset: Offset(
                      _poses[i].dx,
                      _poses[i].dy + 8 * math.sin(t + _poses[i].phase),
                    ),
                    child: Transform.rotate(
                      angle: _poses[i].rot + 0.012 * math.sin(t + _poses[i].phase),
                      child: Transform.scale(
                        scale: _poses[i].scale,
                        child: SizedBox(
                          width: 330,
                          child: _MiniEventCard(
                            ev: widget.events[i],
                            onTap: () => _PortalNav.details(
                              context,
                              widget.publicBase,
                              widget.events[i],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.t, this.ring, this.dot);

  final double t;
  final Color ring;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final m = math.min(size.width, size.height);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ring.withValues(alpha: 0.22);
    final radii = [m * 0.34, m * 0.5, m * 0.68];
    for (var i = 0; i < radii.length; i++) {
      canvas.drawCircle(c, radii[i], ringPaint);
      final a = t * (i.isEven ? 1 : -1) * (1 + i * 0.35) + i * 2.1;
      final p = c + Offset(math.cos(a), math.sin(a)) * radii[i];
      canvas.drawCircle(
        p,
        10,
        Paint()
          ..color = dot.withValues(alpha: 0.28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(p, 4, Paint()..color = dot);
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter old) =>
      old.t != t || old.ring != ring || old.dot != dot;
}

class _MiniEventCard extends StatelessWidget {
  const _MiniEventCard({required this.ev, required this.onTap});

  final PublicEventSummary ev;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: _glass(context, radius: 22, glow: true),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 118,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Cover(url: ev.coverImageUrl, slug: ev.slug),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x22000000), Color(0xAA000000)],
                          ),
                        ),
                      ),
                    ),
                    if (ev.eventTypeFr.isNotEmpty)
                      PositionedDirectional(
                        top: 10,
                        start: 10,
                        end: 10,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _CoverPill(text: ev.eventTypeFr),
                        ),
                      ),
                    PositionedDirectional(
                      bottom: 10,
                      start: 10,
                      child: _CoverPill(
                        icon: Icons.schedule,
                        text: _countdown(ev, now),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ev.titleFr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.event_outlined,
                          size: 15,
                          color: context.cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            AppFormatters.formatDate(ev.startsAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.tt.bodySmall?.copyWith(
                              color: context.cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 18, 10),
      decoration: _glass(context, radius: 999),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.primary.withValues(alpha: 0.18),
            ),
            child: Icon(icon, size: 16, color: cs.primary),
          ),
          const SizedBox(width: 10),
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: value),
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 1100),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) => Text(
              '$v',
              style: context.tt.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: context.tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Search + filters
// ---------------------------------------------------------------------------

class _SearchAndFilters extends ConsumerWidget {
  const _SearchAndFilters({
    required this.types,
    required this.disciplines,
    required this.years,
    required this.typeFilter,
    required this.disciplineFilter,
    required this.periodFilter,
    required this.yearFilter,
    required this.hasFilters,
    required this.resultCount,
    required this.onReset,
  });

  final List<String> types;
  final List<String> disciplines;
  final List<int> years;
  final String typeFilter;
  final String disciplineFilter;
  final String periodFilter;
  final int? yearFilter;
  final bool hasFilters;
  final int resultCount;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = context.cs;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Column(
          children: [
            const _SearchField(),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                _FilterPill(
                  icon: Icons.layers_outlined,
                  label: 'Type',
                  value: typeFilter,
                  options: types,
                  onChanged: (v) =>
                      ref.read(publicTypeFilterProvider.notifier).state = v,
                ),
                _FilterPill(
                  icon: Icons.category_outlined,
                  label: 'Spécialité',
                  value: disciplineFilter,
                  options: disciplines,
                  onChanged: (v) =>
                      ref.read(publicDisciplineFilterProvider.notifier).state =
                          v,
                ),
                _FilterPill(
                  icon: Icons.calendar_today_outlined,
                  label: 'Année',
                  value: yearFilter?.toString() ?? '',
                  options: years.map((y) => '$y').toList(growable: false),
                  onChanged: (v) => ref
                      .read(publicYearFilterProvider.notifier)
                      .state = v.isEmpty ? null : int.tryParse(v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in const [
                  ('toutes', 'Toutes les dates'),
                  ('a_venir', 'À venir'),
                  ('en_cours', 'En cours'),
                  ('passees', 'Passées'),
                ])
                  _PeriodChip(
                    label: item.$2,
                    selected: periodFilter == item.$1,
                    onTap: () => ref
                        .read(publicPeriodFilterProvider.notifier)
                        .state = item.$1,
                  ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              child: hasFilters
                  ? Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            resultCount == 0
                                ? 'Aucun résultat'
                                : resultCount == 1
                                    ? '1 manifestation trouvée'
                                    : '$resultCount manifestations trouvées',
                            style: context.tt.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: onReset,
                            icon: const Icon(Icons.restart_alt, size: 18),
                            label: const Text('Réinitialiser'),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends ConsumerStatefulWidget {
  const _SearchField();

  @override
  ConsumerState<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends ConsumerState<_SearchField> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _push(String value, {bool immediate = false}) {
    _debounce?.cancel();
    final normalized = value.trim();
    if (immediate) {
      ref.read(publicSearchQueryProvider.notifier).state = normalized;
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () {
      ref.read(publicSearchQueryProvider.notifier).state = normalized;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    ref.listen<String>(publicSearchQueryProvider, (prev, next) {
      if (next.isEmpty && _controller.text.isNotEmpty) _controller.clear();
    });
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: _glass(context, radius: 999, glow: _focus.hasFocus)
          .copyWith(
            border: Border.all(
              color: _focus.hasFocus
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: context.isDark ? 0.75 : 1),
              width: _focus.hasFocus ? 1.6 : 1,
            ),
          ),
      child: TextField(
        key: const Key('portal_search'),
        controller: _controller,
        focusNode: _focus,
        onChanged: (v) {
          setState(() {});
          _push(v);
        },
        onSubmitted: (v) => _push(v, immediate: true),
        textInputAction: TextInputAction.search,
        style: context.tt.bodyLarge,
        decoration: InputDecoration(
          hintText: 'Rechercher une manifestation, une entité ou un thème',
          hintStyle: context.tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
          prefixIcon: Icon(Icons.search, color: cs.primary),
          suffixIcon: Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_controller.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Effacer la recherche',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _debounce?.cancel();
                      _controller.clear();
                      ref.read(publicSearchQueryProvider.notifier).state = '';
                      setState(() {});
                    },
                  ),
                const _AiSearchComingSoonChip(),
              ],
            ),
          ),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 18,
          ),
        ),
      ),
    );
  }
}

class _AiSearchComingSoonChip extends StatelessWidget {
  const _AiSearchComingSoonChip();

  void _showPreview(BuildContext context) {
    final cs = context.cs;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cs.primary.withValues(alpha: 0.16),
              ),
              child: Icon(Icons.auto_awesome, color: cs.primary, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('Recherche intelligente (IA)')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _accent.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
              ),
              child: Text(
                'Bientôt disponible',
                style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.isDark ? _accent : cs.primary,
                    ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Posez une question en langage naturel (ex. « conférence IA ouverte en 2027 ») pour trouver instantanément les manifestations et appels à communications adaptés.',
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.45,
                  ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final dark = context.isDark;
    final compact = MediaQuery.sizeOf(context).width < 520;
    return Tooltip(
      message: 'Recherche IA — Bientôt disponible',
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => _showPreview(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: LinearGradient(
              colors: [
                cs.primary.withValues(alpha: dark ? 0.28 : 0.14),
                _accent.withValues(alpha: dark ? 0.16 : 0.24),
              ],
            ),
            border: Border.all(
              color: cs.primary.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome,
                size: 15,
                color: dark ? _accent : cs.primary,
              ),
              const SizedBox(width: 5),
              Text(
                compact ? 'IA' : 'Recherche IA',
                style: context.tt.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: dark ? _accent : cs.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Bientôt',
                  style: context.tt.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: dark ? _onAccent : cs.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PillShell extends StatelessWidget {
  const _PillShell({required this.child, this.active = false});

  final Widget child;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
      decoration: _glass(context, radius: 999, active: active).copyWith(
        color: active
            ? cs.primary.withValues(alpha: context.isDark ? 0.2 : 0.12)
            : null,
      ),
      child: child,
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final active = value.isNotEmpty;
    return PopupMenuButton<String>(
      tooltip: 'Filtrer par $label'.toLowerCase(),
      position: PopupMenuPosition.under,
      enabled: options.isNotEmpty,
      onSelected: onChanged,
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: '',
          child: Row(
            children: [
              Expanded(child: Text('Tous (${label.toLowerCase()})')),
              if (!active) Icon(Icons.check, size: 18, color: cs.primary),
            ],
          ),
        ),
        for (final o in options)
          PopupMenuItem<String>(
            value: o,
            child: Row(
              children: [
                Expanded(child: Text(o)),
                if (o == value) Icon(Icons.check, size: 18, color: cs.primary),
              ],
            ),
          ),
      ],
      child: _PillShell(
        active: active,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: cs.primary),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(
                active ? '$label : $value' : label,
                overflow: TextOverflow.ellipsis,
                style: context.tt.labelLarge?.copyWith(
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.expand_more, size: 20, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: 0.9),
            ),
          ),
          child: Text(
            label,
            style: context.tt.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: selected ? cs.onPrimary : cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Section title
// ---------------------------------------------------------------------------

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 5,
          height: 26,
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            title,
            style: context.tt.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: context.cs.primary.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              '$count',
              style: context.tt.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: context.cs.onSurface,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Carousel (swipe, arrows, dots, auto-advance paused on hover)
// ---------------------------------------------------------------------------

class _EventCarousel extends StatefulWidget {
  const _EventCarousel({
    required this.title,
    required this.events,
    required this.publicBase,
    required this.signedIn,
    required this.popularityById,
    required this.popularIds,
  });

  final String title;
  final List<PublicEventSummary> events;
  final String publicBase;
  final bool signedIn;
  final Map<String, PublicEventPopularity> popularityById;
  final Set<String> popularIds;

  @override
  State<_EventCarousel> createState() => _EventCarouselState();
}

class _EventCarouselState extends State<_EventCarousel> {
  int _index = 0;
  int _direction = 1;
  bool _hover = false;
  Timer? _timer;

  @override
  void didUpdateWidget(covariant _EventCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIds = oldWidget.events.map((e) => e.id).toList(growable: false);
    final newIds = widget.events.map((e) => e.id).toList(growable: false);
    var changed = oldIds.length != newIds.length;
    if (!changed) {
      for (var i = 0; i < oldIds.length; i++) {
        if (oldIds[i] != newIds[i]) {
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      _index = 0;
      _direction = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (!context.reduceMotion) {
      _timer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (!mounted || _hover || widget.events.length < 2) return;
        _go(1);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _go(int delta) {
    final n = widget.events.length;
    if (n < 2) return;
    setState(() {
      _direction = delta >= 0 ? 1 : -1;
      _index = (_index + delta) % n;
      if (_index < 0) _index += n;
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.events.length;
    final index = math.min(math.max(_index, 0), n - 1);
    final ev = widget.events[index];
    final cs = context.cs;

    return MouseRegion(
      onEnter: (_) => _hover = true,
      onExit: (_) => _hover = false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _SectionTitle(title: widget.title, count: n),
                ),
              ),
              if (n > 1) ...[
                if (n <= 8)
                  Row(
                    children: [
                      for (var i = 0; i < n; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == index ? 22 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == index
                                ? (context.isDark ? _accent : cs.primary)
                                : cs.outlineVariant,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                    ],
                  )
                else
                  Text(
                    '${index + 1} / $n',
                    style: context.tt.labelLarge?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(width: 12),
                _ArrowButton(
                  icon: Icons.chevron_left,
                  tooltip: 'Précédent',
                  onTap: () => _go(-1),
                ),
                const SizedBox(width: 6),
                _ArrowButton(
                  icon: Icons.chevron_right,
                  tooltip: 'Suivant',
                  onTap: () => _go(1),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -250) _go(1);
              if (v > 250) _go(-1);
            },
            child: AnimatedSwitcher(
              duration: context.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, if (current != null) current],
              ),
              transitionBuilder: (child, animation) {
                final incoming = child.key == ValueKey<String>(ev.id);
                final offset = Tween<Offset>(
                  begin: Offset(incoming ? 0.06 * _direction : -0.06 * _direction, 0),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: offset, child: child),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<String>(ev.id),
                child: _EventCard(
                  ev: ev,
                  publicBase: widget.publicBase,
                  signedIn: widget.signedIn,
                  popularity: widget.popularityById[ev.id],
                  isPopular: widget.popularIds.contains(ev.id),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: _glass(context, radius: 999),
          child: Icon(icon, color: context.cs.onSurface),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Featured event card
// ---------------------------------------------------------------------------

class _EventCard extends StatefulWidget {
  const _EventCard({
    required this.ev,
    required this.publicBase,
    required this.signedIn,
    required this.popularity,
    required this.isPopular,
  });

  final PublicEventSummary ev;
  final String publicBase;
  final bool signedIn;
  final PublicEventPopularity? popularity;
  final bool isPopular;

  @override
  State<_EventCard> createState() => _EventCardState();
}

class _EventCardState extends State<_EventCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final ev = widget.ev;
    final now = DateTime.now();
    final live = _isLive(ev, now);

    final cover = Stack(
      fit: StackFit.expand,
      children: [
        _Cover(url: ev.coverImageUrl, slug: ev.slug),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x33000000),
                  Color(0x00000000),
                  Color(0xB3000000),
                ],
                stops: [0, 0.45, 1],
              ),
            ),
          ),
        ),
        PositionedDirectional(
          top: 14,
          start: 14,
          end: 86,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (ev.eventTypeFr.isNotEmpty)
                _CoverPill(icon: Icons.layers_outlined, text: ev.eventTypeFr),
              if (widget.isPopular)
                const _CoverPill(
                  icon: Icons.local_fire_department_outlined,
                  text: 'Populaire',
                  accent: true,
                ),
            ],
          ),
        ),
        PositionedDirectional(
          top: 14,
          end: 14,
          child: _DateBadge(date: ev.startsAt.toLocal()),
        ),
        PositionedDirectional(
          bottom: 14,
          start: 14,
          child: _CoverPill(
            icon: live ? null : Icons.schedule,
            text: _countdown(ev, now),
            live: live,
          ),
        ),
      ],
    );

    final open = ev.phase != 'ended';
    final canRegister = open && ev.registrationStatus == 'open';
    final isFull = open && ev.registrationStatus == 'full';
    final canSubmit = open && ev.hasCallForPapers && ev.callStatus == 'open';
    final registrations = widget.popularity?.paidRegistrationCount ?? 0;

    final details = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (ev.disciplineFr.isNotEmpty)
                _TagPill(text: ev.disciplineFr),
              if (!open)
                StatusChip(
                  status: 'ended',
                  customLabel: StringsFr.statusEnded,
                ),
              if (registrations > 0)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.groups_outlined,
                      size: 18,
                      color: context.cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      registrations == 1
                          ? '1 inscription'
                          : '$registrations inscriptions',
                      style: context.tt.labelLarge?.copyWith(
                        color: context.cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            ev.titleFr,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: context.tt.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          if (ev.institutionName.isNotEmpty)
            _InfoRow(icon: Icons.account_balance_outlined, text: ev.institutionName),
          if (ev.venue.isNotEmpty)
            _InfoRow(icon: Icons.place_outlined, text: ev.venue),
          _InfoRow(
            icon: Icons.event_outlined,
            text: _dateRange(ev),
            highlight: true,
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    _PortalNav.details(context, widget.publicBase, ev),
                icon: const Icon(Icons.arrow_forward, size: 18),
                iconAlignment: IconAlignment.end,
                label: const Text('Plus de détails'),
              ),
              if (canRegister)
                FilledButton.icon(
                  onPressed: () => _PortalNav.participate(
                    context,
                    base: widget.publicBase,
                    ev: ev,
                    signedIn: widget.signedIn,
                  ),
                  icon: const Icon(Icons.how_to_reg, size: 18),
                  label: const Text('Participer'),
                ),
              if (isFull) const _TagPill(text: 'Complet', icon: Icons.block),
              if (canSubmit)
                OutlinedButton.icon(
                  onPressed: () => _PortalNav.submit(
                    context,
                    ev: ev,
                    signedIn: widget.signedIn,
                  ),
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: const Text('Soumettre un article'),
                ),
            ],
          ),
        ],
      ),
    );

    return _TiltSpotlight(
      radius: 28,
      child: MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
        decoration: _glass(context, radius: 28, glow: true, active: _hover),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth >= 760;
            if (!horizontal) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(aspectRatio: 16 / 9, child: cover),
                  details,
                ],
              );
            }
            final coverWidth = constraints.maxWidth * 0.43;
            return Stack(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 340),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: coverWidth),
                      Expanded(child: details),
                    ],
                  ),
                ),
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  width: coverWidth,
                  child: cover,
                ),
              ],
            );
          },
        ),
      ),
    ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text, this.highlight = false});

  final IconData icon;
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final color = highlight
        ? (context.isDark ? _accent : cs.primary)
        : cs.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: context.tt.bodyMedium?.copyWith(
                color: highlight ? color : cs.onSurface,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: context.isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: cs.onSurface),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: context.tt.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pill drawn over the cover image (always legible: dark scrim or lime fill).
class _CoverPill extends StatelessWidget {
  const _CoverPill({
    required this.text,
    this.icon,
    this.accent = false,
    this.live = false,
  });

  final String text;
  final IconData? icon;
  final bool accent;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final fg = accent ? _onAccent : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: accent ? _accent : const Color(0x99000000),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent ? _accent : const Color(0x33FFFFFF),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live) ...[
            const _PulseDot(),
            const SizedBox(width: 8),
          ] else if (icon != null) ...[
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              live ? 'En direct · $text' : text,
              overflow: TextOverflow.ellipsis,
              style: context.tt.labelMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: 14,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 14 * (0.5 + _c.value * 0.5),
              height: 14 * (0.5 + _c.value * 0.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _accent.withValues(alpha: 0.5 * (1 - _c.value)),
              ),
            ),
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: _accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const Map<String, String> _mediaToAsset = {
  '/media/icnas-2021.jpg': 'assets/events/icnas-2021.jpg',
  '/media/acm-skyway-2023.jpg': 'assets/events/acm-skyway-2023.jpg',
  '/media/cyber-2025.jpg': 'assets/events/cyber-2025.jpg',
  '/media/icfmd-2025.jpg': 'assets/events/icfmd-2025.jpg',
  '/media/innovation-2026.jpg': 'assets/events/innovation-2026.jpg',
  '/media/microbio-2026.jpg': 'assets/events/microbio-2026.jpg',
  '/media/ubma-campus.jpg': 'assets/brand/ubma-campus.jpg',
  '/media/ubma-logo.jpg': 'assets/brand/ubma-logo.jpg',
};

const Map<String, String> _slugToAsset = {
  'icnas-2021': 'assets/events/icnas-2021.jpg',
  'acm-skyway-2023': 'assets/events/acm-skyway-2023.jpg',
  'cybersecurite-2025': 'assets/events/cyber-2025.jpg',
  'icfmd-2025': 'assets/events/icfmd-2025.jpg',
  'innovation-annaba-2026': 'assets/events/innovation-2026.jpg',
  'microbiologie-innovations-2026': 'assets/events/microbio-2026.jpg',
  'icnas-2027-proposition': 'assets/events/icnas-2021.jpg',
  'icfmd-2027-proposition': 'assets/events/icfmd-2025.jpg',
  'microbiologie-2027-proposition': 'assets/events/microbio-2026.jpg',
  'cybersecurite-2027-proposition': 'assets/events/cyber-2025.jpg',
  'cca-2027-proposition': 'assets/events/cyber-2025.jpg',
  'innovation-annaba-2027-proposition': 'assets/events/innovation-2026.jpg',
  'ecole-reseaux-securite-2027': 'assets/events/icnas-2021.jpg',
  'journee-doctorale-ubma-2027': 'assets/brand/ubma-campus.jpg',
  'workshop-iot-2027': 'assets/events/innovation-2026.jpg',
  'table-ronde-ethique-ia-2027': 'assets/brand/ubma-campus.jpg',
  'colloque-port-annaba-2027': 'assets/brand/ubma-campus.jpg',
  'journee-droit-numerique-2027': 'assets/brand/ubma-campus.jpg',
};

/// Maps a database `cover_image_url` (or fallback `slug`) to a bundled asset path
/// when available, or returns `null` if a remote network URL should be used.
String? resolveEventCoverAsset({String? coverImageUrl, String? slug}) {
  final raw = coverImageUrl?.trim() ?? '';
  if (raw.isNotEmpty) {
    if (raw.startsWith('assets/')) return raw;
    final mapped = _mediaToAsset[raw];
    if (mapped != null) return mapped;
    if (raw.startsWith('/media/')) {
      final fileName = raw.substring('/media/'.length);
      if (fileName.isNotEmpty) return 'assets/events/$fileName';
    }
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return null;
    }
  }
  if (slug != null && slug.isNotEmpty) {
    return _slugToAsset[slug];
  }
  return null;
}

/// Cover image with a designed placeholder (never a broken or grey box).
class _Cover extends StatelessWidget {
  const _Cover({required this.url, this.slug, this.grayscale = false});

  final String? url;
  final String? slug;
  final bool grayscale;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final placeholder = Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(cs.primary, Colors.black, 0.35)!,
                Color.lerp(cs.primary, cs.surface, 0.75)!,
              ],
            ),
          ),
        ),
        CustomPaint(
          painter: _DotGridPainter(Colors.white.withValues(alpha: 0.12)),
        ),
        Center(
          child: Icon(
            Icons.school_outlined,
            size: 64,
            color: Colors.white.withValues(alpha: 0.55),
          ),
        ),
      ],
    );

    final assetPath = resolveEventCoverAsset(coverImageUrl: url, slug: slug);
    final slugFallbackAsset =
        (slug != null && slug!.isNotEmpty) ? _slugToAsset[slug] : null;

    Widget buildFallback() {
      if (slugFallbackAsset != null && slugFallbackAsset != assetPath) {
        return Image.asset(
          slugFallbackAsset,
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.15),
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stack) => placeholder,
        );
      }
      return placeholder;
    }

    Widget image = placeholder;
    if (assetPath != null) {
      image = Stack(
        fit: StackFit.expand,
        children: [
          placeholder,
          Image.asset(
            assetPath,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.15),
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, error, stack) => buildFallback(),
          ),
        ],
      );
    } else if (url != null && url!.isNotEmpty) {
      image = Stack(
        fit: StackFit.expand,
        children: [
          placeholder,
          Image.network(
            url!,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.15),
            frameBuilder: (context, child, frame, sync) {
              if (sync) return child;
              return AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 450),
                child: child,
              );
            },
            errorBuilder: (context, error, stack) => buildFallback(),
          ),
        ],
      );
    }
    if (grayscale) {
      image = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.6, 0.3, 0.1, 0, 0, //
          0.2, 0.7, 0.1, 0, 0, //
          0.2, 0.3, 0.5, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: image,
      );
    }
    return image;
  }
}

class _DotGridPainter extends CustomPainter {
  _DotGridPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (double x = 12; x < size.width; x += 24) {
      for (double y = 12; y < size.height; y += 24) {
        canvas.drawCircle(Offset(x, y), 1.2, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Past events (archive)
// ---------------------------------------------------------------------------

class _PastSection extends StatelessWidget {
  const _PastSection({
    required this.title,
    required this.events,
    required this.publicBase,
  });

  final String title;
  final List<PublicEventSummary> events;
  final String publicBase;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: _SectionTitle(title: title, count: events.length),
        ),
        const SizedBox(height: 6),
        Text(
          'Retrouvez le programme, les actes et les attestations des éditions précédentes.',
          style: context.tt.bodyMedium?.copyWith(
            color: context.cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 980
                ? 3
                : (constraints.maxWidth >= 620 ? 2 : 1);
            const gap = 16.0;
            final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final ev in events)
                  SizedBox(
                    width: w,
                    child: _PastCard(ev: ev, publicBase: publicBase),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _PastCard extends StatefulWidget {
  const _PastCard({required this.ev, required this.publicBase});

  final PublicEventSummary ev;
  final String publicBase;

  @override
  State<_PastCard> createState() => _PastCardState();
}

class _PastCardState extends State<_PastCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final ev = widget.ev;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
        decoration: _glass(context, radius: 22, glow: _hover, active: _hover),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Cover(url: ev.coverImageUrl, slug: ev.slug, grayscale: true),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x99000000)],
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: 12,
                    start: 12,
                    child: const _CoverPill(
                      icon: Icons.inventory_2_outlined,
                      text: 'Terminée',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (ev.eventTypeFr.isNotEmpty) ...[
                    _TagPill(text: ev.eventTypeFr),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    ev.titleFr,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _InfoRow(
                    icon: Icons.event_outlined,
                    text: _dateRange(ev),
                  ),
                  if (ev.institutionName.isNotEmpty)
                    _InfoRow(
                      icon: Icons.account_balance_outlined,
                      text: ev.institutionName,
                    ),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: () => _PortalNav.details(
                      context,
                      widget.publicBase,
                      ev,
                    ),
                    icon: const Icon(Icons.folder_open_outlined, size: 18),
                    label: const Text('Consulter les archives'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Empty state, reveal animation, footer
// ---------------------------------------------------------------------------

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      decoration: _glass(context, radius: 28),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cs.primary.withValues(alpha: 0.16),
              boxShadow: [
                BoxShadow(
                  color: cs.primary.withValues(alpha: 0.3),
                  blurRadius: 40,
                  spreadRadius: -6,
                ),
              ],
            ),
            child: Icon(icon, size: 40, color: cs.primary),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: context.tt.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.restart_alt, size: 18),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class _Reveal extends StatefulWidget {
  const _Reveal({required this.child, this.delayMs = 0});

  final Widget child;
  final int delayMs;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  bool _on = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _on = true);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return widget.child;
    return AnimatedOpacity(
      opacity: _on ? 1 : 0,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _on ? Offset.zero : const Offset(0, 0.04),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final muted = context.tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                cs.primary.withValues(alpha: 0.7),
                Colors.transparent,
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.start,
          runSpacing: 24,
          spacing: 32,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(
                    width: 150,
                    height: 36,
                    child: BrandLogo(height: 36),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Plateforme universitaire de gestion des manifestations scientifiques.',
                    style: muted,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ACCÈS RAPIDE',
                  style: context.tt.labelSmall?.copyWith(
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => context.go('/verify'),
                  child: const Text('Vérifier une attestation'),
                ),
                TextButton(
                  onPressed: () => context.go('/login'),
                  child: const Text(StringsFr.signInButton),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 16,
          runSpacing: 6,
          children: [
            Text('© ${DateTime.now().year} U.events', style: muted),
            Text(
              'Protection des données personnelles — loi 18-07',
              style: muted,
            ),
          ],
        ),
      ],
    );
  }
}


// ---------------------------------------------------------------------------
// Ticker of real types and specialties (tap = filter)
// ---------------------------------------------------------------------------

class _Marquee extends ConsumerStatefulWidget {
  const _Marquee({required this.types, required this.disciplines});

  final List<String> types;
  final List<String> disciplines;

  @override
  ConsumerState<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends ConsumerState<_Marquee> {
  final ScrollController _c = ScrollController();
  bool _running = false;
  bool _hover = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!context.reduceMotion && !_running) {
      _running = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loop());
    }
  }

  Future<void> _loop() async {
    while (mounted && _running) {
      if (_c.hasClients && !_hover) {
        await _c.animateTo(
          _c.offset + 60,
          duration: const Duration(seconds: 1),
          curve: Curves.linear,
        );
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  }

  @override
  void dispose() {
    _running = false;
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = <(String, bool)>[
      ...widget.types.map((e) => (e, true)),
      ...widget.disciplines.map((e) => (e, false)),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return MouseRegion(
      onEnter: (_) => _hover = true,
      onExit: (_) => _hover = false,
      child: SizedBox(
        height: 48,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const LinearGradient(
            colors: [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0, 0.08, 0.92, 1],
          ).createShader(r),
          child: ListView.builder(
            controller: _c,
            scrollDirection: Axis.horizontal,
            physics: context.reduceMotion
                ? const ClampingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            itemBuilder: (context, i) {
              final it = items[i % items.length];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                child: _MarqueeChip(
                  label: it.$1,
                  isType: it.$2,
                  onTap: () {
                    if (it.$2) {
                      ref.read(publicTypeFilterProvider.notifier).state = it.$1;
                    } else {
                      ref.read(publicDisciplineFilterProvider.notifier).state =
                          it.$1;
                    }
                    _scrollToEvents(context);
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MarqueeChip extends StatelessWidget {
  const _MarqueeChip({
    required this.label,
    required this.isType,
    required this.onTap,
  });

  final String label;
  final bool isType;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: _glass(context, radius: 999),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isType ? Icons.layers_outlined : Icons.category_outlined,
                size: 16,
                color: isType ? cs.primary : (context.isDark ? _accent : cs.tertiary),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: context.tt.labelLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3D tilt + cursor spotlight (mouse only, subtle, off with reduced motion)
// ---------------------------------------------------------------------------

class _TiltSpotlight extends StatefulWidget {
  const _TiltSpotlight({
    required this.child,
    this.radius = 24,
    this.maxTilt = 0.03,
  });

  final Widget child;
  final double radius;
  final double maxTilt;

  @override
  State<_TiltSpotlight> createState() => _TiltSpotlightState();
}

class _TiltSpotlightState extends State<_TiltSpotlight> {
  Offset? _n; // pointer position normalized to -1..1

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    final n = _n;
    final transform = (n == null || reduce)
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateX(-n.dy * widget.maxTilt)
            ..rotateY(n.dx * widget.maxTilt));
    return MouseRegion(
      onHover: (e) {
        if (reduce) return;
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize || box.size.isEmpty) return;
        setState(() {
          _n = Offset(
            (e.localPosition.dx / box.size.width) * 2 - 1,
            (e.localPosition.dy / box.size.height) * 2 - 1,
          );
        });
      },
      onExit: (_) => setState(() => _n = null),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        transform: transform,
        transformAlignment: Alignment.center,
        child: Stack(
          children: [
            widget.child,
            if (n != null && !reduce)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(widget.radius),
                      gradient: RadialGradient(
                        center: Alignment(n.dx, n.dy),
                        radius: 0.9,
                        colors: [
                          Colors.white.withValues(alpha: 0.09),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Calendar badge on the cover
// ---------------------------------------------------------------------------

class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date});

  final DateTime date;

  static const _months = [
    'JAN', 'FÉV', 'MARS', 'AVR', 'MAI', 'JUIN',
    'JUIL', 'AOÛT', 'SEPT', 'OCT', 'NOV', 'DÉC',
  ];

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 58,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xB3000000),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${date.day}',
              style: context.tt.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _months[date.month - 1],
              style: context.tt.labelSmall?.copyWith(
                color: _accent,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// "Une plateforme, tous les profils" (bento grid). Keep every claim true:
// only list capabilities that really exist in the product.
// ---------------------------------------------------------------------------

enum _FeatureKind { plain, stepper, verify }

class _Feature {
  const _Feature(
    this.icon,
    this.title,
    this.text, {
    this.span = 1,
    this.kind = _FeatureKind.plain,
  });

  final IconData icon;
  final String title;
  final String text;
  final int span;
  final _FeatureKind kind;
}

const List<_Feature> _features = [
  _Feature(
    Icons.account_tree_outlined,
    'Un circuit de validation clair',
    'Chaque dossier suit le circuit de son type : laboratoire, département, faculté, rectorat. Avis motivé et historique horodaté à chaque étape.',
    span: 2,
    kind: _FeatureKind.stepper,
  ),
  _Feature(
    Icons.visibility_off_outlined,
    'Évaluation en double aveugle',
    'Deux évaluateurs par article, sans conflit d’intérêts, identités masquées.',
  ),
  _Feature(
    Icons.calendar_view_week_outlined,
    'Programme et sessions',
    'Salles, liens vidéo et intervenants à distance, sans chevauchement.',
  ),
  _Feature(
    Icons.credit_card_outlined,
    'Inscription et paiement',
    'Catégories, capacité maximale, paiement par carte CIB et reçu PDF.',
  ),
  _Feature(
    Icons.qr_code_2,
    'Badges et attestations vérifiables',
    'Chaque badge et chaque attestation porte un QR code que tout le monde peut vérifier, sans compte.',
    span: 2,
    kind: _FeatureKind.verify,
  ),
  _Feature(
    Icons.insights_outlined,
    'Tableaux de bord',
    'Suivi par organisateur, faculté et rectorat.',
  ),
];

class _FeaturesSection extends StatelessWidget {
  const _FeaturesSection();

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Text(
            'UNE PLATEFORME, TOUS LES PROFILS',
            style: context.tt.labelMedium?.copyWith(
              letterSpacing: 2.2,
              fontWeight: FontWeight.w800,
              color: context.isDark ? _accent : cs.primary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'De la proposition à l’attestation',
          textAlign: TextAlign.center,
          style: context.tt.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Text(
              'Organisateurs, comités, auteurs, évaluateurs et participants '
              'disposent chacun de leur espace, avec des droits propres à chaque manifestation.',
              textAlign: TextAlign.center,
              style: context.tt.bodyLarge?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 900
                ? 4
                : (constraints.maxWidth >= 560 ? 2 : 1);
            const gap = 16.0;
            final unit = (constraints.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final f in _features)
                  SizedBox(
                    width: math.min(f.span, cols) * unit +
                        (math.min(f.span, cols) - 1) * gap,
                    child: _FeatureTile(feature: f),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature});

  final _Feature feature;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return _TiltSpotlight(
      radius: 24,
      maxTilt: 0.02,
      child: Container(
        constraints: const BoxConstraints(minHeight: 210),
        padding: const EdgeInsets.all(22),
        decoration: _glass(context, radius: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  colors: [
                    cs.primary.withValues(alpha: 0.35),
                    cs.primary.withValues(alpha: 0.12),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: 0.35),
                    blurRadius: 24,
                    spreadRadius: -6,
                  ),
                ],
              ),
              child: Icon(feature.icon, color: cs.onSurface, size: 24),
            ),
            const SizedBox(height: 16),
            Text(
              feature.title,
              style: context.tt.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              feature.text,
              style: context.tt.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            if (feature.kind == _FeatureKind.stepper) ...[
              const SizedBox(height: 16),
              const _MiniStepper(),
            ],
            if (feature.kind == _FeatureKind.verify) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () => context.go('/verify'),
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: const Text('Vérifier une attestation'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniStepper extends StatelessWidget {
  const _MiniStepper();

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    Widget node(String label, {bool done = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: done
                ? cs.primary
                : cs.primary.withValues(alpha: context.isDark ? 0.2 : 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (done) ...[
                Icon(Icons.check, size: 14, color: cs.onPrimary),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: context.tt.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: done ? cs.onPrimary : cs.onSurface,
                ),
              ),
            ],
          ),
        );
    Widget line() => Container(
          width: 28,
          height: 2,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          color: cs.outlineVariant,
        );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        node('N1', done: true),
        line(),
        node('N2', done: true),
        line(),
        node('N3'),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Loading skeleton with shimmer
// ---------------------------------------------------------------------------

class _SlideGradient extends GradientTransform {
  const _SlideGradient(this.slide);

  final double slide;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * slide, 0, 0);
}

class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.child});

  final Widget child;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.14),
            Colors.transparent,
          ],
          stops: const [0.35, 0.5, 0.65],
          transform: _SlideGradient(-1 + 2 * _c.value),
        ).createShader(rect),
        child: child,
      ),
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({this.width, required this.height, this.radius = 16});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: context.cs.onSurface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _PortalSkeleton extends StatelessWidget {
  const _PortalSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 40, 16, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: DesignTokens.contentPublic),
          child: _Shimmer(
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _SkeletonBox(width: 190, height: 34, radius: 99),
                SizedBox(height: 22),
                _SkeletonBox(width: 560, height: 56),
                SizedBox(height: 12),
                _SkeletonBox(width: 380, height: 56),
                SizedBox(height: 22),
                _SkeletonBox(width: 460, height: 18),
                SizedBox(height: 36),
                _SkeletonBox(height: 56, radius: 99),
                SizedBox(height: 40),
                _SkeletonBox(height: 340, radius: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}