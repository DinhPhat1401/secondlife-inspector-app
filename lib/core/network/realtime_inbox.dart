import 'dart:async';

final inboxChanges = StreamController<void>.broadcast();
final chatChanges = StreamController<void>.broadcast();
