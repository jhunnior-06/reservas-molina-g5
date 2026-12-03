// Mapa de asientos: limita la selección, muestra un bloque de pasajero por asiento elegido y,
// en Boletería, permite elegir un pasajero registrado (buscándolo por DNI) o llenar los datos de uno nuevo.
function iniciarMapaAsientos(maximo) {
    const casillas = Array.from(document.querySelectorAll('.sel-asiento'));
    const resumen = document.getElementById('resumen-asientos');
    const boton = document.getElementById('btn-reservar');
    const totalEl = document.getElementById('resumen-total');
    const bloques = Array.from(document.querySelectorAll('.bloque-pasajero'));

    function ajustarBloque(bloque, visible, numero) {
        bloque.hidden = !visible;
        const num = bloque.querySelector('.num-asiento');
        if (num) num.textContent = numero ?? '';
        const nuevo = bloque.querySelector('.modo-pasajero[value="nuevo"]')?.checked === true;
        const parteRegistrado = bloque.querySelector('.parte-registrado');
        const parteNuevo = bloque.querySelector('.parte-nuevo');
        if (parteRegistrado) parteRegistrado.hidden = nuevo;
        if (parteNuevo) parteNuevo.hidden = !nuevo;
        const lista = bloque.querySelector('.sel-pasajero');
        if (lista) lista.required = visible && !nuevo;
        parteNuevo?.querySelectorAll('[data-obligatorio]').forEach(c => { c.required = visible && nuevo; });
    }

    function actualizar() {
        const elegidas = casillas.filter(c => c.checked).map(c => Number(c.value)).sort((a, b) => a - b);
        casillas.forEach(c => {
            if (!c.checked && !c.hasAttribute('data-ocupado')) c.disabled = elegidas.length >= maximo;
        });
        resumen.textContent = elegidas.length ? elegidas.join(' y ') : 'ninguno';
        const total = casillas.filter(c => c.checked).reduce((suma, c) => suma + Number(c.dataset.precio || 0), 0);
        if (totalEl) totalEl.textContent = 'S/ ' + total.toFixed(2);
        bloques.forEach((b, i) => ajustarBloque(b, i === 0 || i < elegidas.length, elegidas[i]));
        boton.disabled = elegidas.length === 0;
    }

    // Búsqueda por DNI, apellidos o código dentro de la lista de pasajeros registrados.
    document.querySelectorAll('.buscar-pasajero').forEach(caja => {
        const lista = caja.parentElement.querySelector('.sel-pasajero');
        caja.addEventListener('input', () => {
            const texto = caja.value.trim().toLowerCase();
            const visibles = [];
            Array.from(lista.options).forEach(o => {
                if (!o.value) return;
                const coincide = !texto || (o.dataset.buscar || '').includes(texto);
                o.hidden = !coincide;
                if (coincide) visibles.push(o);
            });
            if (texto && visibles.length === 1) lista.value = visibles[0].value;
        });
    });

    document.querySelectorAll('.modo-pasajero').forEach(r => r.addEventListener('change', actualizar));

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
