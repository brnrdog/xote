/* The app: `/general`, `/random?show=100`, and joining. */

let screen = location =>
  switch Live.Location.segments(location) {
  | [] => RoomScreen.screen(~room=General, ~count=Message.step)
  | ["join"] => Join.screen(~failed=location->Live.Location.param("failed")->Option.isSome)
  | [name] =>
    let asked = location->Live.Location.param("show")->Option.flatMap(text => Int.fromString(text))
    switch Message.rooms->Array.find(room => Message.roomName(room) == name) {
    | Some(room) =>
      RoomScreen.screen(~room, ~count=asked->Option.getOr(Message.step)->Message.count)
    | None => Live.Screen.denied(NotFound)
    }
  | _ => Live.Screen.denied(NotFound)
  }

let app: Live.App.t = {screen, signIn: _ => "/join"}
