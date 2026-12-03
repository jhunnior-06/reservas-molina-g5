using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Pasajeros;

public class IndexModel : PaginaBase
{
    private readonly PasajeroService _pasajeros;
    private readonly ILogger<IndexModel> _logger;

    public IndexModel(PasajeroService pasajeros, ILogger<IndexModel> logger)
    {
        _pasajeros = pasajeros;
        _logger = logger;
    }

    [BindProperty(SupportsGet = true)]
    public string? Codigo { get; set; }

    public IReadOnlyList<Pasajero> Pasajeros { get; private set; } = [];

    /// <summary>Asientos vigentes de cada pasajero en salidas que todavía no parten.</summary>
    public ILookup<int, AsientoPasajero> Asientos { get; private set; } = Array.Empty<AsientoPasajero>().ToLookup(a => a.PasajeroId);

    public async Task OnGetAsync(CancellationToken ct)
    {
        Pasajeros = await _pasajeros.ListarAsync(Codigo, ct);
        try
        {
            Asientos = (await _pasajeros.ListarAsientosAsync(ct)).ToLookup(a => a.PasajeroId);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            // Si falta instalar database/12_boletos_y_asientos.sql, la lista se muestra sin la columna de asientos.
            _logger.LogWarning(ex, "No se pudieron leer los asientos de los pasajeros.");
        }
    }

    public async Task<IActionResult> OnPostDesactivarAsync(int id, CancellationToken ct)
    {
        var resultado = await IntentarAsync(async () =>
        {
            await _pasajeros.DesactivarAsync(id, ct);
            Exito("Pasajero desactivado.");
        });
        return resultado ?? RedirectToPage();
    }
}
