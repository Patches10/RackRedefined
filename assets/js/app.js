// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/rack_designs"
import topbar from "../vendor/topbar"

// Rack elevation drag and drop (see RackDesignsWeb.ProjectLive.ElevationTab).
// Palette parts carry data-drag-part, placed devices data-drag-device, and
// every U row is a [data-slot]. On drop we push the bottom U the item
// should occupy, keeping the row the user grabbed under the cursor.
const RackDnD = {
  mounted() {
    this.drag = null
    const rowPx = parseInt(this.el.dataset.rowPx || "20", 10)
    const target = this.el.dataset.target

    this.onDragStart = e => {
      const part = e.target.closest && e.target.closest("[data-drag-part]")
      const dev = e.target.closest && e.target.closest("[data-drag-device]")
      const src = part || dev
      if (!src) return
      const ru = parseInt(src.dataset.ru || "1", 10) || 1
      let grabRow = 0
      if (dev) {
        const rect = dev.getBoundingClientRect()
        grabRow = Math.min(ru - 1, Math.max(0, Math.floor((e.clientY - rect.top) / rowPx)))
      }
      this.drag = {kind: part ? "part" : "device", id: (part ? part.dataset.dragPart : dev.dataset.dragDevice), ru: Math.max(ru, 1), grabRow}
      e.dataTransfer.effectAllowed = "move"
      e.dataTransfer.setData("text/plain", this.drag.kind + ":" + this.drag.id)
    }
    this.onDragOver = e => {
      const slot = this.slotAt(e)
      if (!slot || !this.drag) return
      e.preventDefault()
      this.clearHover()
      // Highlight every row the item would cover.
      const top = parseInt(slot.dataset.u, 10) + this.drag.grabRow
      const rack = slot.dataset.rack
      for (let u = top; u > top - this.drag.ru; u--) {
        const s = this.el.querySelector(`[data-slot][data-rack="${rack}"][data-u="${u}"]`)
        if (s) s.classList.add("drop-hover")
      }
    }
    this.onDrop = e => {
      const slot = this.slotAt(e)
      if (!slot || !this.drag) return
      e.preventDefault()
      const top = parseInt(slot.dataset.u, 10) + this.drag.grabRow
      const bottom = top - this.drag.ru + 1
      this.pushEventTo(target, "drop", {kind: this.drag.kind, id: this.drag.id, rack: slot.dataset.rack, u: bottom})
      this.drag = null
      this.clearHover()
    }
    this.onDragEnd = () => { this.drag = null; this.clearHover() }

    // The palette lives outside this element, so listen on the document.
    document.addEventListener("dragstart", this.onDragStart)
    document.addEventListener("dragend", this.onDragEnd)
    this.el.addEventListener("dragover", this.onDragOver)
    this.el.addEventListener("drop", this.onDrop)
  },
  // Devices sit on top of slots, so find the slot under the pointer even
  // when hovering over a device.
  slotAt(e) {
    const direct = e.target.closest && e.target.closest("[data-slot]")
    if (direct) return direct
    return document.elementsFromPoint(e.clientX, e.clientY).find(el => el.matches && el.matches("[data-slot]")) || null
  },
  clearHover() {
    this.el.querySelectorAll(".drop-hover").forEach(s => s.classList.remove("drop-hover"))
  },
  destroyed() {
    document.removeEventListener("dragstart", this.onDragStart)
    document.removeEventListener("dragend", this.onDragEnd)
  }
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, RackDnD},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

