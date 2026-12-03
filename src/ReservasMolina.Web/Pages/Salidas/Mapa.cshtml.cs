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

    /// <summary>Boletería ve a los pasajeros con nombre y documento para buscarlos por DNI.</summary>
    public IReadOnlyList<Pasajero> PasajerosBoleteria { get; private set; } = [];

    public bool EsBoleteria => User.IsInRole(nameof(Perfil.Boleteria));

    /// <summary>"registrado" (se elige de la lista) o "nuevo" (Boletería llena sus datos).</summary>
    [BindProperty]
    public string Modo1 { get; set; } = ModoRegistrado;

    [BindProperty]
    public string Modo2 { get; set; } = ModoRegistrado;

    [BindProperty]
    public ReservasMolina.Web.Pages.Pasajeros.EditarModel.FormularioPasajero Nuevo1 { get; set; } = new();

    [BindProperty]
    public ReservasMolina.Web.Pages.Pasajeros.EditarModel.FormularioPasajero Nuevo2 { get; set; } = new();

    public const string ModoRegistrado = "registrado";
    public const string ModoNuevo = "nuevo";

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
        // Los datos de "pasajero nuevo" se validan en PasajeroService solo si se usan.
        ModelState.Clear();

        var numeros = Asientos.Distinct().OrderBy(n => n).ToList();

        ReservaCreada? creada = null;
        var resultado = await IntentarAsync(async () =>
        {
            int? p1 = Pasajero1, p2 = Pasajero2;
            if (EsBoleteria)
            {
                // Si la persona no estaba registrada, se registra (o se reutiliza si su documento ya existe).
                if (numeros.Count >= 1 && Modo1 == ModoNuevo)
                    p1 = await _pasajeros.ObtenerOCrearAsync(Nuevo1.ADatos(), ct);
                if (numeros.Count >= 2 && Modo2 == ModoNuevo)
                    p2 = await _pasajeros.ObtenerOCrearAsync(Nuevo2.ADatos(), ct);
            }

            var asientos = numeros
                .Select((numero, i) => new AsientoSolicitado(numero, (i == 0 ? p1 : p2) ?? 0))
                .ToList();
            creada = await _reservas.CrearAsync(new SolicitudReserva(id, p1 ?? 0, asientos), ct);
        });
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
        if (EsBoleteria)
            PasajerosBoleteria = (await _pasajeros.ListarAsync(null, ct))
                .Where(p => p.Activo)
                .OrderBy(p => p.NombreCompleto, StringComparer.CurrentCultureIgnoreCase)
                .ToList();
        else
            Pasajeros = await _pasajeros.ListarOpcionesAsync(ct);
        return true;
    }
}
