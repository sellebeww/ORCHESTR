export const Copy = {
  mounted() {
    this.copy = async () => {
      const input = document.getElementById(this.el.dataset.copyInput)
      const status = document.getElementById(this.el.id + "-status")
      if (!input || !status) return

      try {
        await navigator.clipboard.writeText(input.value)
        status.textContent = "Tautan disalin."
      } catch {
        input.focus()
        input.select()
        input.setSelectionRange(0, input.value.length)
        status.textContent = "Tautan dipilih. Gunakan perintah salin perangkat Anda."
      }
    }

    this.el.addEventListener("click", this.copy)
  },

  destroyed() {
    this.el.removeEventListener("click", this.copy)
  }
}
