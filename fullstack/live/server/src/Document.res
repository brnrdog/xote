/***
The HTML around every page. Internal to Xote Live: an app adds to it with `head`
and `lang` of `Server.config`.
*/

let escape = text =>
  text
  ->String.replaceAll("&", "&amp;")
  ->String.replaceAll("<", "&lt;")
  ->String.replaceAll(">", "&gt;")
  ->String.replaceAll("\"", "&quot;")

let make = (~assets: Assets.t, ~lang, ~head) => {
  let address = name => `${Assets.path}${name}?${assets.build}`
  let style = assets.hasStyle ? `<link rel="stylesheet" href="${address(Assets.style)}">` : ""
  (~title, ~content, ~data) =>
    `<!doctype html>
<html lang="${escape(lang)}">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>${escape(title)}</title>
    ${style}
    <script type="module" src="${address(Assets.script)}"></script>
    ${head}
  </head>
  <body>
    <div id="${Live.Wire.rootId}">${content}</div>
    ${data}
  </body>
</html>
`
}
