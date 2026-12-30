/* The HTML around every page. */

let escape = text =>
  text
  ->String.replaceAll("&", "&amp;")
  ->String.replaceAll("<", "&lt;")
  ->String.replaceAll(">", "&gt;")
  ->String.replaceAll("\"", "&quot;")

let make = (~build, {title, content, data}: KitServer.Server.document) =>
  `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>${escape(title)}</title>
    <link rel="stylesheet" href="/assets/app.css?${build}">
    <script type="module" src="/assets/client.js?${build}"></script>
  </head>
  <body>
    <div id="root">${content}</div>
    ${data}
  </body>
</html>
`
