export const LastSync = {
  mounted() {
    this.recordSync()
  },

  updated() {
    this.recordSync()
  },

  recordSync() {
    const clock = this.el.querySelector("[data-last-sync]")
    if (clock.textContent !== this.el.dataset.syncTime) {
      clock.textContent = this.el.dataset.syncTime
    }
  },
}
