// Mapa de asientos: limita la selección y muestra el segundo pasajero solo si hay dos asientos.
function iniciarMapaAsientos(maximo) {
    const casillas = Array.from(document.querySelectorAll('.sel-asiento'));
    const resumen = document.getElementById('resumen-asientos');
    const bloque2 = document.getElementById('bloque-pasajero2');
    const pasajero2 = bloque2?.querySelector('select');
    const boton = document.getElementById('btn-reservar');
    const totalEl = document.getElementById('resumen-total');

    function actualizar() {
        const elegidas = casillas.filter(c => c.checked).map(c => Number(c.value)).sort((a, b) => a - b);
        casillas.forEach(c => {
            if (!c.checked && !c.hasAttribute('data-ocupado')) c.disabled = elegidas.length >= maximo;
        });
        resumen.textContent = elegidas.length ? elegidas.join(' y ') : 'ninguno';
        const total = casillas.filter(c => c.checked).reduce((suma, c) => suma + Number(c.dataset.precio || 0), 0);
        if (totalEl) totalEl.textContent = 'S/ ' + total.toFixed(2);
        bloque2.hidden = elegidas.length < 2;
        pasajero2.required = elegidas.length >= 2;
        boton.disabled = elegidas.length === 0;
    }

    // Los asientos ocupados vienen deshabilitados desde el servidor: se marcan para no habilitarlos.
    casillas.filter(c => c.disabled).forEach(c => c.setAttribute('data-ocupado', ''));
    casillas.forEach(c => c.addEventListener('change', actualizar));
    actualizar();
}

// Cuenta regresiva de las retenciones en "Mis reservas".
document.querySelectorAll('.cuenta-regresiva').forEach(el => {
    let segundos = Number(el.dataset.segundos);
    const pintar = () => {
        if (segundos <= 0) { el.textContent = 'Vencida'; el.classList.add('text-danger'); return; }
        const m = Math.floor(segundos / 60), s = segundos % 60;
        el.textContent = `Vence en ${m}:${String(s).padStart(2, '0')}`;
        segundos--;
        setTimeout(pintar, 1000);
    };
    pintar();
});
