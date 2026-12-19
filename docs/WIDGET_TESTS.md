# Writing a widget test that touches the database

A screen test that reads or writes SQLite has three traps in it. All three were
hit on the way to the downloads test, and each one hangs the whole file instead
of failing it, which is the worst way to find out.

## 1. The fake clock

`testWidgets` runs the body inside a fake async zone. A real database call, a
file read or a process started there **never completes**: its continuation is
scheduled on a clock that only moves when you pump. The test does not fail, it
sits there until the runner gives up.

- Seed rows inside `tester.runAsync`.
- Pump outside it.
- If the screen loads on its own in `initState`, give that load a real moment
  (`runAsync` with a 250 ms delay) and then `pump()` — otherwise the provider is
  disposed mid-flight and the test ends on "used after being disposed".

```dart
await tester.runAsync(() async {
  await services.downloadRepository.upsert(task);   // real IO, real time
});

await tester.pumpWidget(app);                        // fake clock, drawing only

await tester.runAsync(() async {                     // let initState's load finish
  await Future<void>.delayed(const Duration(milliseconds: 250));
});
await tester.pump();
```

## 2. Anything that shells out or talks to the platform

- `DiskInfo.freeBytes` runs `df` on Linux and asks a method channel on Android.
  Inject a subclass that returns a number. A real `Process.run` inside the fake
  clock is trap 1 again.
- `video_player` has no test implementation: assert on a `PlayerProvider`
  subclass that records `playItem` calls instead of waiting for a picture.
- `DownloadEngine` starts timers. Inject a subclass whose `pump()` does nothing
  for any test that is not about the queue.

## 3. Assert what the screen owns

The screen owns the wiring: which button, which callback, which provider call.
It does not own the file on disk or the row in the database — those have their
own tests. A spy on the provider proves the tap arrived without dragging the
whole engine into the widget tree.

## The one that proves nothing

A test that passes on the old code does not protect the fix. Before calling a
test done, `git stash` the fix and run it: it has to fail. The playlists test in
`test/unit/playlists_test.dart` covers real behaviour but does **not** protect
the `ConflictAlgorithm.replace` fix in `playlist_dao`, because renaming goes
through `update` and never touches `insert`. Say so in the report instead of
counting it as green.
