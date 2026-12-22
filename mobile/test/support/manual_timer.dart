import 'dart:async';

final class ManualTimer implements Timer {
  ManualTimer(this._onTick);

  final void Function(Timer timer) _onTick;
  bool _active = true;
  int _ticks = 0;

  void fire([int times = 1]) {
    for (var index = 0; index < times && _active; index++) {
      _ticks++;
      _onTick(this);
    }
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => _ticks;
}

final class ManualTimerFactory {
  final created = <ManualTimer>[];

  Timer call(Duration period, void Function(Timer timer) onTick) {
    final timer = ManualTimer(onTick);
    created.add(timer);
    return timer;
  }

  ManualTimer get last => created.last;
}
