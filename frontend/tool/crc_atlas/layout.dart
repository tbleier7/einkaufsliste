// <module>
// Where each card goes: the onion, drawn as nested rounded rectangles — a grid
// at the core, a frame around it for every ring after, and the dev tooling on
// a slab underneath. Runs once per granularity, over whatever cards that view
// happens to hold.
// </module>
//
// The core ring is a plain grid. Every ring after it is a *frame* around the
// one inside — its cards are walked around the perimeter, top strip first,
// then right, bottom and left. The frame is made exactly as thick as it needs
// to be to hold its cards, which is why a ring with 28 classes wraps a ring
// with 3 in a band two cards deep rather than a ring ten times the radius.
//
// Card size is uniform (see [kCardW]/[kCardH]), so every position here is
// exact and the page never has to re-measure.
library;

import 'model.dart';

const int _gap = 22;
const int _pad = 30;
const int _label = 38;

// <description>
// Decides where everything sits: the core ring as a grid, each ring after it
// as a frame exactly thick enough to wrap the one inside, and a file's cards
// in touching slots so a rectangle can be drawn around them. Every position is
// exact, so the page never has to re-measure.
// </description>
/// Places every card of every view. The views are laid out apart from each
/// other — a module card and the class cards it stands for are never on the
/// canvas at the same time, so neither has to make room for the other. An
/// opened folder is laid out the same way in its own rings.
void layoutAtlas(Atlas atlas) => atlas.views.forEach(layoutView);

/// Places every card and records the ring rectangles on [view], in whatever
/// rings the view is drawn in.
void layoutView(AtlasView view) {
  final boxes = <RingBox>[];
  final ordered = _orderedByRing(view);

  // The core is a grid; nothing wraps it.
  final core = ordered[0] ?? const <CrcCard>[];
  final cols = _gridColumns(core.length);
  final rows = _grid(core, cols, _pad, _pad + _label);
  var box = _Rect(
    0,
    0,
    cols * (kCardW + _gap) - _gap + _pad * 2,
    (rows == 0 ? 1 : rows) * (kCardH + _gap) - _gap + _pad * 2 + _label,
  );
  boxes.add(_boxOf(view.rings[0], box, core.length));

  // Every later ring is a frame around the previous one.
  for (final ring in view.rings.skip(1)) {
    final cards = ordered[ring.n] ?? const <CrcCard>[];
    final thickness = _thicknessFor(cards, box);
    final frame = _frameFor(box, thickness);
    _walk(cards, _perimeterSlots(frame, box, thickness));

    boxes.add(_boxOf(ring, frame, cards.length));
    box = frame;
  }

  // Shift the whole onion positive, then park anything outside it below.
  final dx = -box.x;
  final dy = -box.y;
  for (final card in view.cards) {
    if (card.ring != null) {
      card
        ..x += dx
        ..y += dy;
    }
  }
  view.ringBoxes = [
    for (final b in boxes)
      RingBox(b.ring, b.x + dx, b.y + dy, b.w, b.h, b.count),
  ];

  _layoutOutside(view, below: box.h, width: box.w);
}

/// Cards outside the onion — dev tooling — get a plain slab underneath it,
/// deliberately detached so nothing suggests they are part of the app.
void _layoutOutside(AtlasView view, {required int below, required int width}) {
  final outside = view.cards.where((c) => c.ring == null).toList();
  if (outside.isEmpty) {
    view.outside = {};
    return;
  }

  final top = below + 90;
  final cols = ((width - _pad * 2 + _gap) ~/ (kCardW + _gap)).clamp(1, 8);
  final rows = _grid(outside, cols, _pad, top + _label + _pad);

  view.outside = {
    'x': 0,
    'y': top,
    'w': width,
    'h': rows * (kCardH + _gap) - _gap + _pad * 2 + _label,
    'count': outside.length,
  };
}

/// The rectangle a frame [t] cards deep occupies around [inner].
_Rect _frameFor(_Rect inner, int t) => _Rect(
      inner.x - (t * (kCardW + _gap) + _pad),
      inner.y - (t * (kCardH + _gap) + _pad),
      inner.w + 2 * (t * (kCardW + _gap) + _pad),
      inner.h + 2 * (t * (kCardH + _gap) + _pad),
    );

/// How many cards deep the frame must be to hold [cards] around the perimeter
/// of [inner]. Capacity is the real walk rather than a formula beside it, so
/// the two can never disagree — and the walk skips slots to keep a file's
/// cards together, which a count of slots would not see. Six deep is absurd.
int _thicknessFor(List<CrcCard> cards, _Rect inner) {
  for (var t = 1; t <= 6; t++) {
    if (_walk(cards, _perimeterSlots(_frameFor(inner, t), inner, t))) return t;
  }
  return 6;
}

/// Puts [cards] on [slots] in order, keeping every file's cards in touching
/// slots so the page can draw one rectangle around them. A run that would
/// straddle a corner of the frame steps over the corner instead of splitting.
/// False when the slots run out.
bool _walk(List<CrcCard> cards, List<(int, int)> slots) {
  var slot = 0;
  for (final run in _runs(cards)) {
    while (slot + run.length <= slots.length &&
        !_straight(slots, slot, run.length)) {
      slot++;
    }
    if (slot + run.length > slots.length) return false;
    for (final card in run) {
      _put(card, slots[slot++]);
    }
  }
  return true;
}

/// Consecutive cards declared by the same file. The scan sorts cards by file
/// within a ring, so a file is always one run — and a run is what gets boxed.
List<List<CrcCard>> _runs(List<CrcCard> cards) {
  final runs = <List<CrcCard>>[];
  for (final card in cards) {
    if (runs.isNotEmpty && runs.last.first.file == card.file) {
      runs.last.add(card);
    } else {
      runs.add([card]);
    }
  }
  return runs;
}

/// Whether [n] slots from [start] each touch the next — a straight run along
/// one side of a frame, which is the only shape a tight rectangle can enclose.
bool _straight(List<(int, int)> slots, int start, int n) {
  for (var i = start; i < start + n - 1; i++) {
    if (!_touching(slots[i], slots[i + 1])) return false;
  }
  return true;
}

/// Fills a [cols]-wide grid from ([x0], [y0]) — the core ring and the tooling
/// slab, neither of which wraps anything. A file's run never shares a row with
/// another file unless both fit whole, and a run too wide for the grid takes
/// its rows to itself, so a rectangle around a run never swallows a stranger.
/// Returns the rows used.
int _grid(List<CrcCard> cards, int cols, int x0, int y0) {
  var row = 0;
  var col = 0;
  for (final run in _runs(cards)) {
    if (col > 0 && col + run.length > cols) {
      row++;
      col = 0;
    }
    for (final card in run) {
      card
        ..x = x0 + col * (kCardW + _gap)
        ..y = y0 + row * (kCardH + _gap);
      if (++col == cols) {
        row++;
        col = 0;
      }
    }
    if (run.length > cols && col > 0) {
      row++;
      col = 0;
    }
  }
  return col > 0 ? row + 1 : row;
}

/// Two slots share an edge — side by side, or one directly under the other.
/// Order does not matter: the bottom row of a frame runs right to left and the
/// left column runs upwards, so the second half of a pair can land first.
bool _touching((int, int) a, (int, int) b) {
  final dx = (b.$1 - a.$1).abs();
  final dy = (b.$2 - a.$2).abs();
  return (dy == 0 && dx == kCardW + _gap) || (dx == 0 && dy == kCardH + _gap);
}

void _put(CrcCard card, (int, int) slot) => card
  ..x = slot.$1
  ..y = slot.$2;

/// Positions around the frame, in reading order: across the top, down the
/// right, back across the bottom, up the left.
///
/// The top and bottom rows span the full width and so own the corners; the
/// side columns run only between them. Letting a side column start level with
/// the inner box instead would clip the last card of the top row.
List<(int, int)> _perimeterSlots(_Rect frame, _Rect inner, int t) {
  final slots = <(int, int)>[];
  final perRow = ((frame.w - _pad * 2 + _gap) ~/ (kCardW + _gap)).clamp(1, 99);

  final topY = frame.y + _pad + _label;
  final bottomY = inner.y + inner.h + _pad;
  final sideY = topY + t * (kCardH + _gap);
  final perCol = ((bottomY - sideY + _gap) ~/ (kCardH + _gap)).clamp(0, 99);

  for (var row = 0; row < t; row++) {
    for (var i = 0; i < perRow; i++) {
      slots.add((
        frame.x + _pad + i * (kCardW + _gap),
        topY + row * (kCardH + _gap),
      ));
    }
  }
  for (var col = 0; col < t; col++) {
    for (var i = 0; i < perCol; i++) {
      slots.add((
        inner.x + inner.w + _pad + col * (kCardW + _gap),
        sideY + i * (kCardH + _gap),
      ));
    }
  }
  for (var row = t - 1; row >= 0; row--) {
    for (var i = perRow - 1; i >= 0; i--) {
      slots.add((
        frame.x + _pad + i * (kCardW + _gap),
        bottomY + row * (kCardH + _gap),
      ));
    }
  }
  for (var col = t - 1; col >= 0; col--) {
    for (var i = perCol - 1; i >= 0; i--) {
      slots.add((
        inner.x - _pad - (col + 1) * (kCardW + _gap) + _gap,
        sideY + i * (kCardH + _gap),
      ));
    }
  }
  return slots;
}

Map<int, List<CrcCard>> _orderedByRing(AtlasView view) {
  final byRing = <int, List<CrcCard>>{};
  for (final card in view.inOnion) {
    byRing.putIfAbsent(card.ring!, () => []).add(card);
  }
  return byRing;
}

int _gridColumns(int n) => n <= 1 ? 1 : (n <= 4 ? 2 : 3);

RingBox _boxOf(CrcRing ring, _Rect r, int count) =>
    RingBox(ring, r.x, r.y, r.w, r.h, count);

class _Rect {
  _Rect(this.x, this.y, this.w, this.h);

  final int x;
  final int y;
  final int w;
  final int h;
}
