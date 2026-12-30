let segments = (location: Router.location) =>
  location.pathname->String.split("/")->Array.filter(part => part != "")->Array.map(decodeURIComponent)

@new external searchParams: string => 'params = "URLSearchParams"
@send external getParam: ('params, string) => Null.t<string> = "get"

let param = (location: Router.location, name) =>
  searchParams(location.search)->getParam(name)->Null.toOption

let href = (location: Router.location) => location.pathname ++ location.search
