part of 'wrapped_screen.dart';

/// The colors of a story: a full page of one, the writing in another.
enum _Look {
  intro(Color(0xFF2B0A5E), Color(0xFFFFD84D), Color(0xFFFF5C8A)),
  mint(Color(0xFFB8F5D0), Color(0xFF0B2B20), Color(0xFF3FBF86)),
  coral(Color(0xFFFF7A59), Color(0xFF2A0710), Color(0xFFFFC94D)),
  night(Color(0xFF10163A), Color(0xFFE9ECFF), Color(0xFF4B5BFF)),
  lemon(Color(0xFFFFE45C), Color(0xFF241A00), Color(0xFFFF8FB8)),
  wine(Color(0xFF4A0D2E), Color(0xFFFFD9E6), Color(0xFFFF4D6D)),
  sky(Color(0xFFBFE3FF), Color(0xFF07243D), Color(0xFF5B8CFF));

  const _Look(this.paper, this.ink, this.accent);

  final Color paper;
  final Color ink;
  final Color accent;

  bool get dark => paper.computeLuminance() < 0.3;
}

/// The stories, in the order they are told. One without data is left out.
enum _Story {
  intro(_Look.intro, waits: true),
  minutes(_Look.mint),
  introTrack(_Look.night),
  genres(_Look.lemon),
  age(_Look.coral, waits: true),
  journey(_Look.sky),
  songs(_Look.wine),
  status(_Look.lemon),
  artists(_Look.night),
  cards(_Look.mint, waits: true),
  albums(_Look.coral, waits: true),
  playlists(_Look.sky),
  place(_Look.wine),
  past(_Look.mint),
  summary(_Look.intro, waits: true);

  const _Story(this.look, {this.waits = false});

  final _Look look;

  /// Something to do in it: the time does not run.
  final bool waits;

  bool has(WrappedReport report) => switch (this) {
    intro || minutes || introTrack || songs || artists || summary => true,
    genres => report.genres.isNotEmpty,
    age => report.age != null,
    journey => report.songs.length >= 3,
    status => report.status != null,
    cards => report.cards.isNotEmpty,
    albums => report.albums.isNotEmpty,
    playlists => report.playlists.isNotEmpty,
    place => report.place != null,
    past => report.past.isNotEmpty,
  };
}

/// Large plain shapes behind the writing, different for every story.
class _Shapes extends CustomPainter {
  const _Shapes(this.look, this.seed);

  final _Look look;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = look.paper);
    final fill = Paint()..color = look.accent.withValues(alpha: look.dark ? 0.42 : 0.5);
    final unit = size.shortestSide;
    switch (seed % 4) {
      case 0:
        // Rings leaving a corner.
        final ring = Paint()
          ..color = fill.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * 0.07;
        for (var i = 1; i <= 4; i++) {
          canvas.drawCircle(Offset(size.width, size.height * 0.96), unit * 0.17 * i, ring);
        }
      case 1:
        // The bars of an equalizer, from the bottom.
        const heights = [0.10, 0.19, 0.13, 0.25, 0.16, 0.22, 0.12];
        final width = size.width / heights.length;
        for (final (i, height) in heights.indexed) {
          canvas.drawRect(
            Rect.fromLTWH(i * width + 3, size.height * (1 - height), width - 6, size.height * height),
            fill,
          );
        }
      case 2:
        // A record coming in from the top.
        final middle = Offset(size.width * 0.92, size.height * 0.1);
        canvas.drawCircle(middle, unit * 0.46, fill);
        canvas.drawCircle(middle, unit * 0.15, Paint()..color = look.paper);
      default:
        // A wave across the bottom.
        final path = Path()..moveTo(0, size.height * 0.86);
        for (var x = 0.0; x <= size.width; x += 6) {
          path.lineTo(
            x,
            size.height * 0.86 + math.sin(x / size.width * math.pi * 3) * size.height * 0.05,
          );
        }
        path
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(path, fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Shapes old) => old.look != look || old.seed != seed;
}

/// Makes a story smaller when the phone is too short for it.
class _Fit extends StatelessWidget {
  const _Fit({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(width: box.maxWidth, child: child),
    ),
  );
}

class _Big extends StatelessWidget {
  const _Big(this.text, {this.size = 40, this.lines});

  final String text;
  final double size;
  final int? lines;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: lines,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    style: TextStyle(fontSize: size, height: 1.02, fontWeight: FontWeight.w900, letterSpacing: -1),
  );
}

/// A number that counts up to itself.
class _Count extends StatelessWidget {
  const _Count(this.value, {required this.size});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final still = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.reduceMotion;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? value.toDouble() : 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (context, shown, _) => Semantics(
          label: _number(value),
          excludeSemantics: true,
          child: _Big(_number(shown.round()), size: size),
        ),
      ),
    );
  }
}

/// Whether the page is being turned into a picture: the buttons hide.
class _Sharing extends InheritedWidget {
  const _Sharing(this.now, {required super.child});

  final bool now;

  @override
  bool updateShouldNotify(_Sharing old) => old.now != now;
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.icon, this.look, this.onPressed);

  final String label;
  final IconData icon;
  final _Look look;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: !(context.dependOnInheritedWidgetOfExactType<_Sharing>()?.now ?? false),
    maintainSize: true,
    maintainAnimation: true,
    maintainState: true,
    child: _button(context),
  );

  Widget _button(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: look.ink,
      foregroundColor: look.paper,
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: const StadiumBorder(),
      textStyle: DefaultTextStyle.of(
        context,
      ).style.copyWith(fontSize: 15, fontWeight: FontWeight.w800),
    ),
    icon: Icon(icon, size: 20),
    label: Text(label),
  );
}

class _Minutes extends StatelessWidget {
  const _Minutes(this.report);

  final WrappedReport report;

  @override
  Widget build(BuildContext context) {
    final hours = report.time.inHours;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Big('Hai ascoltato musica per', size: 26),
        const SizedBox(height: AppSpacing.sm),
        _Count(report.time.inMinutes, size: 92),
        const _Big('minuti', size: 40),
        const SizedBox(height: AppSpacing.xl),
        Text(
          hours >= 48
              ? 'Sono ${_number(hours)} ore: ${(hours / 24).toStringAsFixed(1).replaceAll('.', ',')} '
                    'giorni interi senza mai fermarti.'
              : 'Sono ${_number(hours)} ore di musica.',
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${_times(report.plays)} di ${_number(report.songCount)} brani, '
          'in ${report.activeDays} giorni diversi.',
        ),
        if (report.busiestDay case final day?) ...[
          const SizedBox(height: AppSpacing.sm),
          Text('Il giorno più intenso: ${_date(day)}, con ${report.busiestTime.inMinutes} minuti.'),
        ],
      ],
    );
  }
}

class _IntroTrack extends StatelessWidget {
  const _IntroTrack(this.first);

  final PlayEvent first;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _Big('È cominciato tutto con questo brano', size: 30),
      const SizedBox(height: AppSpacing.xl),
      AppCover(url: first.song.thumbnailUrl, size: 230, radius: AppRadius.md),
      const SizedBox(height: AppSpacing.lg),
      _Big(first.song.title, size: 30, lines: 2),
      const SizedBox(height: 4),
      Text(first.song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
      const SizedBox(height: AppSpacing.md),
      Text(
        'Il primo ascolto registrato nel ${first.at.year}: ${_date(first.at)}, '
        'alle ${first.at.hour}:${'${first.at.minute}'.padLeft(2, '0')}.',
      ),
    ],
  );
}

class _Genres extends StatelessWidget {
  const _Genres(this.report, this.look, {required this.onPlay});

  final WrappedReport report;
  final _Look look;
  final ValueChanged<WrappedEntry> onPlay;

  @override
  Widget build(BuildContext context) {
    final top = report.genres.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Big('Hai esplorato ${report.genreCount} generi', size: 34),
        const SizedBox(height: AppSpacing.sm),
        const Text('Tocca un genere per ascoltare il brano che lo rappresenta.'),
        const SizedBox(height: AppSpacing.xl),
        for (final (index, genre) in top.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: FractionallySizedBox(
              // As wide as it was played, never too narrow for its name.
              widthFactor: 0.62 + 0.38 * genre.plays / top.first.plays,
              child: BounceButton(
                onPressed: () => onPlay(genre),
                child: Container(
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                  decoration: BoxDecoration(
                    color: look.ink,
                    borderRadius: BorderRadius.circular(29),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${index + 1}',
                        style: TextStyle(color: look.accent, fontWeight: FontWeight.w900, fontSize: 20),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          genre.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: look.paper,
                            fontWeight: FontWeight.w800,
                            fontSize: 19,
                          ),
                        ),
                      ),
                      Icon(AppIcons.play, color: look.paper),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Age extends StatelessWidget {
  const _Age(
    this.report,
    this.look, {
    required this.guess,
    required this.shown,
    required this.onGuess,
    required this.onShow,
  });

  final WrappedReport report;
  final _Look look;
  final double guess;
  final bool shown;
  final ValueChanged<double> onGuess;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final age = report.age!;
    final off = (guess.round() - age.age).abs();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: shown
          ? [
              const _Big('La tua età d\'ascolto è', size: 28),
              _Count(age.age, size: 170),
              Text(
                off == 0
                    ? 'Indovinato al primo colpo!'
                    : 'Avevi detto ${guess.round()}: ${off <= 5 ? 'ci sei andato vicino.' : 'sorpresa.'}',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Hai ascoltato soprattutto musica uscita tra il ${age.from} e il ${age.to}: '
                'di solito ci si lega a quella dei propri 16-21 anni.',
              ),
            ]
          : [
              const _Big('Quanti anni ha la tua musica?', size: 40),
              const SizedBox(height: AppSpacing.md),
              const Text('Prova a indovinare la tua età d\'ascolto.'),
              const SizedBox(height: AppSpacing.xl),
              Center(child: _Big('${guess.round()}', size: 96)),
              Slider(
                value: guess,
                min: 16,
                max: 100,
                divisions: 84,
                label: '${guess.round()} anni',
                activeColor: look.ink,
                inactiveColor: look.ink.withValues(alpha: 0.25),
                onChanged: onGuess,
              ),
              const SizedBox(height: AppSpacing.lg),
              Center(child: _Pill('Scopri', AppIcons.smart, look, onShow)),
            ],
    );
  }
}

class _Journey extends StatelessWidget {
  const _Journey(this.report);

  final WrappedReport report;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _Big('Com\'è andata con i tuoi tre brani', size: 34),
      const SizedBox(height: AppSpacing.xl),
      for (final (index, song) in report.songs.take(3).indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xl),
          child: Row(
            children: [
              AppCover(url: song.cover, size: 104, radius: AppRadius.md),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${index + 1}. ${song.name}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, height: 1.15),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _times(song.plays),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Primo ascolto: ${_date(song.first)}'
                      '${song.first.year == report.year ? '' : ' ${song.first.year}'}',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// The first five of something, and the way to the month by month.
class _Top extends StatelessWidget {
  const _Top({
    required this.title,
    this.subtitle,
    required this.entries,
    required this.look,
    required this.onReceipt,
    this.circle = false,
    this.extra,
  });

  final String title;
  final String? subtitle;
  final List<WrappedEntry> entries;
  final _Look look;
  final VoidCallback onReceipt;
  final bool circle;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Big(title, size: 38),
      if (subtitle != null) ...[const SizedBox(height: 6), Text(subtitle!)],
      const SizedBox(height: AppSpacing.xl),
      for (final (index, entry) in entries.take(5).indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Row(
            children: [
              SizedBox(width: 34, child: _Big('${index + 1}', size: 28)),
              AppCover(url: entry.cover, size: 62, radius: AppRadius.sm, circle: circle),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      [if (entry.detail.isNotEmpty) entry.detail, _times(entry.plays)].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          if (entries.length >= 3) _Pill('Mese per mese', AppIcons.stats, look, onReceipt),
          ?extra,
        ],
      ),
    ],
  );
}

class _PortraitStory extends StatelessWidget {
  const _PortraitStory(this.lead, this.portrait, {this.songs = const []});

  final String lead;
  final Portrait portrait;
  final List<WrappedEntry> songs;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(lead, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
      const SizedBox(height: AppSpacing.lg),
      _Big(portrait.title, size: 52),
      const SizedBox(height: AppSpacing.lg),
      Text(portrait.text, style: const TextStyle(fontSize: 19)),
      if (songs.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.xl),
        Row(
          children: [
            for (final song in songs)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: AppCover(url: song.cover, size: 88, radius: AppRadius.md),
              ),
          ],
        ),
      ],
    ],
  );
}

/// Pages to swipe, with the next one peeping in.
class _Deck extends StatefulWidget {
  const _Deck({required this.share, required this.children});

  final double share;
  final List<Widget> children;

  @override
  State<_Deck> createState() => _DeckState();
}

class _DeckState extends State<_Deck> {
  late final PageController _pages = PageController(viewportFraction: widget.share);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PageView(controller: _pages, padEnds: false, children: widget.children);
}

/// The cards of the five artists, to swipe through.
class _Cards extends StatelessWidget {
  const _Cards(this.cards);

  final List<ArtistCard> cards;

  static const List<_Look> _looks = [_Look.wine, _Look.night, _Look.coral, _Look.intro, _Look.lemon];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _Big('Le carte dei tuoi artisti', size: 32),
      const SizedBox(height: AppSpacing.lg),
      SizedBox(
        height: 480,
        child: _Deck(
          share: 0.9,
          children: [
            for (final (index, card) in cards.indexed)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: _card(index, card, _looks[index % _looks.length]),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _card(int index, ArtistCard card, _Look look) {
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    final first = card.artist.first;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: ColoredBox(
        color: look.paper,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: look.ink),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: _Big(card.artist.name, size: 26, lines: 1)),
                    _Big('#${index + 1}', size: 26),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: LayoutBuilder(
                        builder: (context, box) => AppCover(
                          url: card.topSong.thumbnailUrl,
                          size: box.maxWidth,
                          radius: AppRadius.md,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                line('Potenza d\'ascolto', '${card.power} / 1000'),
                line('Minuti', _number(card.artist.time.inMinutes)),
                line('Brano preferito', card.topSong.title),
                line('Brani diversi', '${card.songs}'),
                line('Giorni insieme', '${card.days}'),
                line('Primo ascolto', '${_date(first)} ${first.year}'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The albums of the year, to flip through as in a crate.
class _Crate extends StatelessWidget {
  const _Crate(this.albums, this.look, {required this.onReceipt});

  final List<WrappedEntry> albums;
  final _Look look;
  final VoidCallback onReceipt;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _Big('I tuoi album top', size: 38),
      const SizedBox(height: AppSpacing.sm),
      const Text('Quelli ascoltati quasi per intero.'),
      const SizedBox(height: AppSpacing.xl),
      SizedBox(
        height: 340,
        child: _Deck(
          share: 0.8,
          children: [
            for (final (index, album) in albums.take(5).indexed)
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: LayoutBuilder(
                          builder: (context, box) => AppCover(
                            url: album.cover,
                            size: box.maxWidth,
                            radius: AppRadius.md,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      '${index + 1}. ${album.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      '${album.detail} · ${_times(album.plays)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      if (albums.length >= 3) ...[
        const SizedBox(height: AppSpacing.lg),
        _Pill('Mese per mese', AppIcons.stats, look, onReceipt),
      ],
    ],
  );
}

class _Past extends StatelessWidget {
  const _Past(this.report);

  final WrappedReport report;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _Big('La macchina del tempo', size: 40),
      const SizedBox(height: AppSpacing.sm),
      const Text('Chi avevi nelle cuffie, anno per anno.'),
      const SizedBox(height: AppSpacing.xl),
      for (final (year, time, artist, song) in [
        (report.year, report.time, report.artists.first.name, report.songs.first.song!),
        for (final past in report.past.take(4)) (past.year, past.time, past.artist, past.song),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.lg),
          child: Row(
            children: [
              AppCover(url: song.thumbnailUrl, size: 72, radius: AppRadius.sm),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$year', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    Text(
                      '$artist · ${song.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text('${_number(time.inMinutes)} minuti', style: const TextStyle(fontSize: 14)),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Everything on one page: the one to share.
class _Summary extends StatelessWidget {
  const _Summary(this.report, this.look);

  final WrappedReport report;
  final _Look look;

  @override
  Widget build(BuildContext context) {
    Widget column(String title, List<WrappedEntry> entries) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: look.accent, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final (index, entry) in entries.take(5).indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text(
                '${index + 1}  ${entry.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
        ],
      ),
    );
    Widget fact(String title, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: look.accent, fontWeight: FontWeight.w800)),
          _Big(value, size: 28, lines: 1),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: AppCover(url: report.artists.first.cover, size: 220, radius: AppRadius.md),
        ),
        const SizedBox(height: AppSpacing.xl),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            column('Artisti top', report.artists),
            const SizedBox(width: AppSpacing.lg),
            column('Brani top', report.songs),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fact('Minuti ascoltati', _number(report.time.inMinutes)),
            const SizedBox(width: AppSpacing.lg),
            if (report.genres.isNotEmpty)
              fact('Genere top', report.genres.first.name)
            else
              fact('Brani diversi', _number(report.songCount)),
          ],
        ),
      ],
    );
  }
}

/// The plays of the first twenty, month by month.
class _Receipt extends StatelessWidget {
  const _Receipt({required this.title, required this.year, required this.entries});

  final String title;
  final int year;
  final List<WrappedEntry> entries;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle('$title del $year, mese per mese'),
        for (final (index, entry) in entries.take(20).indexed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${index + 1}. ${entry.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: cs.onSurface, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(_times(entry.plays), style: AppText.caption(cs)),
                  ],
                ),
                const SizedBox(height: 6),
                _bars(cs, entry.months),
              ],
            ),
          ),
      ],
    );
  }

  Widget _bars(ColorScheme cs, List<int> months) {
    final most = months.reduce(math.max);
    return Semantics(
      label: [
        for (final (i, plays) in months.indexed)
          if (plays > 0) '${_months[i]} $plays',
      ].join(', '),
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, plays) in months.indexed)
            Expanded(
              child: Column(
                children: [
                  Text(plays == 0 ? '' : '$plays', style: AppText.caption(cs).copyWith(fontSize: 10)),
                  Container(
                    height: 3 + 26 * plays / math.max(1, most),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: plays == 0 ? cs.surfaceContainerHighest : cs.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _months[i][0].toUpperCase(),
                    style: AppText.caption(cs).copyWith(fontSize: 10),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
