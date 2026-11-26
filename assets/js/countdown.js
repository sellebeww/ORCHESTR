const format = seconds => {
  const minutes = String(Math.floor(seconds / 60)).padStart(2, "0")
  return `${minutes}:${String(seconds % 60).padStart(2, "0")}`
}

export const Countdown = {
  mounted() {
    this.motion = window.matchMedia("(prefers-reduced-motion: reduce)")
    this.sync()
    this.timer = window.setInterval(() => this.tick(), 250)
  },

  updated() {
    this.sync()
  },

  destroyed() {
    window.clearInterval(this.timer)
  },

  sync() {
    const target = Number(this.el.dataset.targetMs)
    const serverNow = Number(this.el.dataset.serverNowMs)

    if (target !== this.target || serverNow !== this.serverNow) {
      this.target = target
      this.serverNow = serverNow
      this.sampledAt = performance.now()
    }

    this.tick()
  },

  tick() {
    const remaining = this.target - this.serverNow - (performance.now() - this.sampledAt)
    const text = this.el.querySelector("[data-countdown-text]")
    const status = this.el.querySelector("[data-countdown-status]")
    if (!text || !status) return

    if (this.el.dataset.mode === "undo") {
      const expired = remaining < 0
      const button = this.el.querySelector("button")
      if (button) button.disabled = expired
      this.write(text, format(Math.max(0, Math.ceil(remaining / 1000))))
      this.write(status, expired ? "Waktu untuk mengurungkan habis" : "")
      return
    }

    const overrun = remaining < 0
    const seconds = overrun ? Math.floor(-remaining / 1000) : Math.ceil(remaining / 1000)
    this.el.dataset.overrun = String(overrun)
    this.el.dataset.reducedMotion = String(this.motion.matches)
    this.write(text, format(seconds))
    this.write(status, overrun ? "Lewat durasi" : "Sisa waktu")
  },

  write(element, text) {
    if (element.textContent !== text) element.textContent = text
  }
}
