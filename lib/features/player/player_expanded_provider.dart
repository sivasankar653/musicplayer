import 'package:flutter_riverpod/flutter_riverpod.dart';

class PlayerExpandedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void expand() => state = true;
  void collapse() => state = false;
  void toggle() => state = !state;
}

final playerExpandedProvider =
    NotifierProvider<PlayerExpandedNotifier, bool>(PlayerExpandedNotifier.new);
