// Markdown editor implementation: OverType. This is a *separate esbuild entry
// point*, not part of application.js — the editor is only needed on ~4 pages,
// and CodeMirror used to be 67% of the app bundle on every single page.
//
// It has to be an entry point rather than a dynamic import(): esbuild here runs
// without --splitting and Propshaft serves digested paths only, so a code-split
// chunk would 404 in production. `markdown_editor_tags` (ApplicationHelper)
// decides which of these bundles a page loads; only one is ever sent.
//
// The page-facing contract is `window.LievikEditor`, shared with
// editor_easymde.js — see markdown_editor_controller.js.
import OverType from "overtype"

// OverType's own solar/cave themes look like a foreign widget in here, so the
// palettes are the app's "Soft Sutnar" tokens (application.tailwind.css):
// warm neutrals, route blue for headings and the cursor, ink for emphasis.
const LIGHT_THEME = {
  name: "lievik-light",
  colors: {
    bgPrimary: "#ffffff", bgSecondary: "#f8f7f4",
    text: "#2d2f33", textPrimary: "#2d2f33", textSecondary: "#77756f",
    h1: "#2a3b4f", h2: "#3d5879", h3: "#4a6a91",
    strong: "#2d2f33", em: "#3e3f43", del: "#77756f",
    link: "#4a6a91", code: "#44604b", codeBg: "#f1f0ec",
    blockquote: "#77756f", hr: "#cfccc4",
    syntaxMarker: "rgba(119, 117, 111, 0.55)", syntax: "#a6a39c",
    cursor: "#4a6a91", selection: "rgba(95, 127, 166, 0.18)",
    listMarker: "#4a6a91", rawLine: "#77756f",
    border: "#cfccc4", hoverBg: "#f1f0ec", primary: "#4a6a91",
    toolbarBg: "#f8f7f4", toolbarIcon: "#5b5a57",
    toolbarHover: "#e4e2dc", toolbarActive: "#e0e7f0",
    placeholder: "#a6a39c"
  }
}

const DARK_THEME = {
  name: "lievik-dark",
  colors: {
    bgPrimary: "#202124", bgSecondary: "#2c2d31",
    text: "#e4e2dc", textPrimary: "#e4e2dc", textSecondary: "#a6a39c",
    h1: "#c5d2e2", h2: "#a2b5cd", h3: "#86a0c0",
    strong: "#f1f0ec", em: "#cfccc4", del: "#a6a39c",
    link: "#86a0c0", code: "#8db394", codeBg: "#17181a",
    blockquote: "#a6a39c", hr: "#3e3f43",
    syntaxMarker: "rgba(166, 163, 156, 0.6)", syntax: "#5b5a57",
    cursor: "#86a0c0", selection: "rgba(134, 160, 192, 0.25)",
    listMarker: "#86a0c0", rawLine: "#a6a39c",
    border: "#3e3f43", hoverBg: "#2c2d31", primary: "#86a0c0",
    toolbarBg: "#2c2d31", toolbarIcon: "#a6a39c",
    toolbarHover: "#3e3f43", toolbarActive: "#2a3b4f",
    placeholder: "#5b5a57"
  }
}

// OverType builds its stylesheet at runtime and appends a <style> to <head>,
// with no nonce option of its own. Under `style-src 'self' 'nonce-…'` that
// element is blocked and the editor renders completely unstyled — the invisible
// textarea stops lining up with the preview underneath it, which is the whole
// trick. Stamping the nonce before insertion is what lets it through; the
// attribute has to be set on the element *before* it enters the document.
function applyTheme() {
  const theme = document.documentElement.classList.contains("dark") ? DARK_THEME : LIGHT_THEME
  const nonce = document.querySelector("meta[name=csp-nonce]")?.content

  if (!nonce) {
    OverType.setTheme(theme)
    return
  }

  const append = document.head.appendChild.bind(document.head)
  document.head.appendChild = (element) => {
    if (element.tagName === "STYLE") element.nonce = nonce
    return append(element)
  }

  try {
    OverType.setTheme(theme)
  } finally {
    document.head.appendChild = append
  }
}

applyTheme()

// theme_controller.js fires this whenever the mode changes; without it the
// editor stays in light colours inside a dark page.
document.addEventListener("lievik:theme", applyTheme)

window.LievikEditor = {
  name: "overtype",

  mount(textarea, { placeholder, minHeight, onChange }) {
    // The Rails textarea stays in the form and stays authoritative — it is what
    // gets posted. OverType renders into a sibling.
    textarea.classList.add("hidden")

    const mountPoint = document.createElement("div")
    // Framed like the app's other fields (application.tailwind.css).
    mountPoint.className = "lievik-editor"
    textarea.insertAdjacentElement("afterend", mountPoint)

    const [editor] = new OverType(mountPoint, {
      toolbar: true,
      value: textarea.value,
      placeholder,
      autoResize: true,
      // These two go through parseInt(), so px only: "70vh" silently becomes
      // 70 pixels and the editor collapses to one line.
      minHeight,
      maxHeight: "800px",
      // The reason to be here at all, half of it: this is a real <textarea>, so
      // the browser's spellchecker and mobile autocorrect work. CodeMirror
      // could not do this, which is why the old editor passed spellChecker:false.
      spellcheck: true,
      smartLists: true,
      // Fires from inside the constructor, before `editor` is assigned — the
      // handler must not reach back into this object.
      onChange: (value) => onChange(value)
    })

    return {
      getValue: () => editor.getValue(),
      setValue: (value) => editor.setValue(value),
      destroy() {
        editor.destroy()
        mountPoint.remove()
        textarea.classList.remove("hidden")
      }
    }
  }
}

// Turbo can append this script to <head> after the Stimulus controller has
// already connected, so announce readiness instead of assuming load order.
document.dispatchEvent(new Event("lievik:editor-ready"))
