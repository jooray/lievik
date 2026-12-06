import { Controller } from "@hotwired/stimulus"
import { t } from "../lib/i18n"

export default class extends Controller {
  static targets = [
    "nip07Section", "extensionButton", "extensionButtonLabel",
    "pollingIndicator", "pollingLabel",
    "errorMessage", "errorText", "config", "qrSection",
    "expiredNotice", "staleNotice",
    "bunkerSection", "bunkerInput", "bunkerButton",
    "authChallenge", "authChallengeLink"
  ]

  connect() {
    this.pollInterval = null
    this.checkNip07Extension()
    this.watchForegroundReturn()
    this.startPolling()
    // A full page unload (tab closed, address typed) does not disconnect
    // Stimulus, so catch it here. `persisted` means the page went into the
    // back/forward cache and may come back, so leave the login pending then.
    this.pagehideHandler = (event) => { if (!event.persisted) this.cancelPendingLogin() }
    window.addEventListener("pagehide", this.pagehideHandler)
  }

  disconnect() {
    window.removeEventListener("pagehide", this.pagehideHandler)
    // Turbo navigated away from the login page: the pending login is abandoned.
    this.cancelPendingLogin()
    this.stopPolling()
    if (this.nip07Timer) clearInterval(this.nip07Timer)
    if (this.staleTimer) clearTimeout(this.staleTimer)
    if (this.visibilityHandler) {
      document.removeEventListener("visibilitychange", this.visibilityHandler)
    }
  }

  // Tell the server the user left without signing in, so the relay listener
  // stops now rather than at the end of the approval window. Not sent once a
  // login succeeded (signedIn) - the callback consumes the session itself.
  cancelPendingLogin() {
    if (this.cancelSent || this.signedIn) return
    this.cancelSent = true
    const token = document.querySelector('meta[name="csrf-token"]')?.content
    const body = new FormData()
    if (token) body.append("authenticity_token", token)
    navigator.sendBeacon?.("/auth/nostr/cancel", body)
  }

  // Extensions inject window.nostr asynchronously, so a single check on connect
  // misses the ones that are a little slow and the button never appears at all.
  // Poll briefly, then give up rather than run forever.
  checkNip07Extension() {
    if (this.revealExtension()) return

    let waited = 0
    this.nip07Timer = setInterval(() => {
      waited += 150
      if (this.revealExtension() || waited >= 3000) clearInterval(this.nip07Timer)
    }, 150)
  }

  revealExtension() {
    if (typeof window.nostr === "undefined") return false
    this.nip07SectionTarget.classList.remove("hidden")
    return true
  }

  // A mobile browser may suspend this page while the signer app is in the
  // foreground. The nostrconnect reply is an ephemeral event that cannot be
  // replayed, so a missed one is unrecoverable: after coming back, give it a
  // moment and then offer a fresh code instead of spinning indefinitely.
  watchForegroundReturn() {
    this.visibilityHandler = () => {
      if (document.visibilityState !== "visible") return
      if (!this.pollInterval) return
      if (this.staleTimer) clearTimeout(this.staleTimer)
      this.staleTimer = setTimeout(() => {
        if (this.pollInterval && this.hasStaleNoticeTarget) {
          this.staleNoticeTarget.classList.remove("hidden")
        }
      }, 3000)
    }
    document.addEventListener("visibilitychange", this.visibilityHandler)
  }

  // bunker://: the user pastes a link naming their signer and we speak first.
  async connectBunker(event) {
    if (event) event.preventDefault()

    const uri = this.bunkerInputTarget.value.trim()
    if (!uri) {
      this.showError(t("nostr_login.paste_bunker_first"))
      return
    }

    this.hideError()
    this.bunkerButtonTarget.disabled = true
    const originalLabel = this.bunkerButtonTarget.textContent
    this.bunkerButtonTarget.textContent = t("nostr_login.connecting")

    try {
      const response = await fetch(this.configTarget.dataset.nostrLoginBunkerUrl, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content
        },
        body: JSON.stringify({ bunker_uri: uri })
      })
      const data = await response.json()

      if (!data.ok) {
        this.showError(data.error || t("nostr_login.bunker_unusable"))
        return
      }

      // The server replaced this browser's pending session, so any notice from
      // the previous one is stale. Resume polling against the new one.
      if (this.hasStaleNoticeTarget) this.staleNoticeTarget.classList.add("hidden")
      if (this.hasExpiredNoticeTarget) this.expiredNoticeTarget.classList.add("hidden")
      if (this.hasPollingIndicatorTarget) this.pollingIndicatorTarget.classList.remove("hidden")
      if (this.hasPollingLabelTarget) this.pollingLabelTarget.textContent = t("nostr_login.waiting_approval")
      this.stopPolling()
      this.startPolling()
    } catch (error) {
      console.error("Bunker connect error:", error)
      this.showError(t("nostr_login.server_unreachable"))
    } finally {
      this.bunkerButtonTarget.disabled = false
      this.bunkerButtonTarget.textContent = originalLabel
    }
  }

  // Surfaced only for a pending request from the pinned signer; the server
  // already refused anything that is not an https URL.
  showAuthChallenge(url) {
    if (!this.hasAuthChallengeTarget) return
    this.authChallengeLinkTarget.href = url
    this.authChallengeTarget.classList.remove("hidden")
  }

  async loginWithExtension() {
    if (typeof window.nostr === "undefined") {
      this.showError(t("nostr_login.no_extension"))
      return
    }

    this.extensionButtonTarget.disabled = true
    this.extensionButtonTarget.innerHTML = `
      <svg class="animate-spin h-5 w-5" viewBox="0 0 24 24">
        <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4" fill="none"/>
        <path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"/>
      </svg>
      ${escapeHtml(t("nostr_login.connecting"))}
    `

    try {
      // Get public key from extension
      const pubkey = await window.nostr.getPublicKey()

      if (!pubkey) {
        this.showError(t("nostr_login.no_pubkey"))
        this.resetButton()
        return
      }

      // Sign the challenge issued by this Rails session.
      const authEvent = {
        kind: 22242,
        created_at: Math.floor(Date.now() / 1000),
        tags: [
          ["challenge", this.configTarget.dataset.nostrLoginChallenge],
          // Binds the proof to this host so it cannot be replayed at another site.
          ["domain", this.configTarget.dataset.nostrLoginDomain]
        ],
        content: "Sign in to Lievik"
      }

      // Sign the event
      const signedEvent = await window.nostr.signEvent(authEvent)

      const callbackUrl = this.configTarget.dataset.nostrLoginCallbackUrl
      const form = document.createElement("form")
      form.method = "post"
      form.action = callbackUrl
      form.innerHTML = `
        <input type="hidden" name="authenticity_token" value="${document.querySelector('meta[name="csrf-token"]').content}">
        <input type="hidden" name="signed_event">
      `
      form.querySelector('[name="signed_event"]').value = JSON.stringify(signedEvent)
      document.body.appendChild(form)
      form.submit()
    } catch (error) {
      console.error("NIP-07 login error:", error)
      this.showError(t("nostr_login.extension_error", { message: error.message || t("nostr_login.unknown_error") }))
      this.resetButton()
    }
  }

  startPolling() {
    if (this.pollInterval) return
    const pollUrl = this.configTarget.dataset.nostrLoginPollUrl

    // A poll can outlive its 3s tick; without this guard the ticker fires again
    // while one is still in flight and the requests overlap.
    this.pollRequestInFlight = false

    // The approval window is 5 minutes; polling past it can never succeed, so
    // cap the attempts as a backstop even if the server never says "expired".
    const maxAttempts = Math.ceil((10 * 60 * 1000) / 3000)
    let attempts = 0
    let consecutiveErrors = 0

    this.pollInterval = setInterval(async () => {
      if (++attempts > maxAttempts) {
        this.showExpired()
        return
      }

      if (this.pollRequestInFlight) return
      this.pollRequestInFlight = true

      try {
        const response = await fetch(pollUrl)
        const data = await response.json()
        consecutiveErrors = 0

        if (data.authenticated) {
          this.stopPolling()
          window.location.href = data.redirect_url
          return
        }

        if (data.expired) {
          this.showExpired()
          return
        }

        if (data.auth_url && data.auth_url !== this.shownAuthUrl) {
          this.shownAuthUrl = data.auth_url
          this.showAuthChallenge(data.auth_url)
        }
      } catch (error) {
        console.error("Polling error:", error)
        if (++consecutiveErrors >= 5) {
          this.stopPolling()
          this.showError(t("nostr_login.lost_connection"))
        }
      } finally {
        this.pollRequestInFlight = false
      }
    }, 3000)
  }

  showExpired() {
    this.stopPolling()

    if (this.hasPollingIndicatorTarget) this.pollingIndicatorTarget.classList.add("hidden")
    if (this.hasQrSectionTarget) this.qrSectionTarget.classList.add("hidden")
    // The stale hint and the expired notice both offer a fresh code; showing
    // both at once just says the same thing twice.
    if (this.hasStaleNoticeTarget) this.staleNoticeTarget.classList.add("hidden")
    if (this.hasAuthChallengeTarget) this.authChallengeTarget.classList.add("hidden")
    if (this.hasExpiredNoticeTarget) this.expiredNoticeTarget.classList.remove("hidden")
    // The bunker section deliberately stays: pasting a link mints a brand new
    // session, so it is a working way out of an expired code rather than a
    // dead control.
  }

  stopPolling() {
    if (this.pollInterval) {
      clearInterval(this.pollInterval)
      this.pollInterval = null
    }
  }

  showError(message) {
    this.errorMessageTarget.classList.remove("hidden")
    this.errorTextTarget.textContent = message
  }

  hideError() {
    this.errorMessageTarget.classList.add("hidden")
  }

  resetButton() {
    this.extensionButtonTarget.disabled = false
    this.extensionButtonTarget.innerHTML = `
      <svg class="h-5 w-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M13.828 10.172a4 4 0 00-5.656 0l-4 4a4 4 0 105.656 5.656l1.102-1.101m-.758-4.899a4 4 0 005.656 0l4-4a4 4 0 00-5.656-5.656l-1.1 1.1"/>
      </svg>
      ${escapeHtml(t("nostr_login.extension_button"))}
    `
  }

}

// Translations are trusted, but they land in innerHTML, so keep them inert.
function escapeHtml(text) {
  const div = document.createElement("div")
  div.textContent = text
  return div.innerHTML
}
