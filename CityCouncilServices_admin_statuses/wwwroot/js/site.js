// Shared client-side enhancements. Server-side validation remains authoritative.
document.addEventListener('DOMContentLoaded', () => {
    document.querySelectorAll('form').forEach(form => form.addEventListener('submit', e => {
        // Якщо відправку скасовано (confirm(...) -> false або власна перевірка), кнопку не блокуємо.
        if (e.defaultPrevented) return;
        const btn = form.querySelector('button[type="submit"],button:not([type])');
        if (btn && !btn.dataset.noBusy) {
            btn.dataset.originalText = btn.textContent;
            setTimeout(() => { btn.disabled = true; btn.textContent = 'Зачекайте…'; }, 0);
        }
    }));
});
// Повернення кнопкам початкового вигляду, якщо сторінку показано з кешу браузера (кнопка «Назад»).
window.addEventListener('pageshow', e => {
    if (!e.persisted) return;
    document.querySelectorAll('button[data-original-text]').forEach(b => { b.disabled = false; b.textContent = b.dataset.originalText; });
});
