/* The app: `/general`, `/random?show=100`, and joining. */

let screen = location =>
  switch Kit.Location.segments(location) {
  | [] => RoomScreen.screen(~room=General, ~count=Message.step)
  | ["join"] => Join.screen(~failed=location->Kit.Location.param("failed")->Option.isSome)
  | [name] =>
    let asked = location->Kit.Location.param("show")->Option.flatMap(text => Int.fromString(text))
    switch Message.rooms->Array.find(room => Message.roomName(room) == name) {
    | Some(room) =>
      RoomScreen.screen(~room, ~count=asked->Option.getOr(Message.step)->Message.count)
    | None => Kit.Screen.denied(NotFound)
    }
  | _ => Kit.Screen.denied(NotFound)
  }

let app: Kit.App.t = {screen, signIn: _ => "/join"}
