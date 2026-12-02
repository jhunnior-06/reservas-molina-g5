using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Salidas;

public class MapaModel : PaginaBase
{
    private readonly SalidaService _salidas;
    private readonly ReservaService _reservas;
    private readonly PasajeroService _pasajeros;

    public MapaModel(SalidaService salidas, ReservaService reservas, PasajeroService pasajeros)
    {
        _salidas = salidas;
        _reservas = reservas;
        _pasajeros = pasajeros;
    }

    public MapaSalida? Mapa { get; private set; }

    public IReadOnlyList<PasajeroOpcion> Pasajeros { get; private set; } = [];

    public string? MensajeError { get; private set; }

    [BindProperty]
    public List<short> Asientos { get; set; } = [];

    [BindProperty]
    public int? Pasajero1 { get; set; }

    [BindProperty]
    public int? Pasajero2 { get; set; }

    public async Task<IActionResult> OnGetAsync(int id, CancellationToken ct) =>
        await CargarAsync(id, ct) ? Page() : NotFound();

    public async Task<IActionResult> OnPostAsync(int id, CancellationToken ct)
    {
        var numeros = Asientos.Distinct().OrderBy(n => n).ToList();
        var asientos = numeros
            .Select((numero, i) => new AsientoSolicitado(numero, (i == 0 ? Pasajero1 : Pasajero2) ?? 0))
            .ToList();
        var solicitud = new SolicitudReserva(id, Pasajero1 ?? 0, asientos);

        ReservaCreada? creada = null;
        var resultado = await IntentarAsync(async () => creada = await _reservas.CrearAsync(solicitud, ct));
        if (resultado is not null) return resultado;

        if (creada is not null)
        {
            Exito($"Reserva {creada.ReservaId} registrada (asientos {string.Join(" y ", numeros)}). " +
                  $"Pague el total o sepárela con un adelanto antes de las {HoraLima.DesdeUtc(creada.VenceUtc):HH:mm} (hora de Lima).");
            return RedirectToPage("/Reservas/Index");
        }

        // El error se muestra en la misma página con el mapa actualizado.
        MensajeError = TempData[ClaveError] as string;
        TempData.Remove(ClaveError);
        return await CargarAsync(id, ct) ? Page() : NotFound();
    }

    private async Task<bool> CargarAsync(int id, CancellationToken ct)
    {
        Mapa = await _salidas.ObtenerMapaAsync(id, ct);
        if (Mapa is null) return false;
        Pasajeros = await _pasajeros.ListarOpcionesAsync(ct);
        return true;
    }
}
