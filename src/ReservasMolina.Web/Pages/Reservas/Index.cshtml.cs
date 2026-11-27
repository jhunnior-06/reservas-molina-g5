using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Reservas;

public class IndexModel : PaginaBase
{
    private readonly ReservaService _reservas;

    public IndexModel(ReservaService reservas) => _reservas = reservas;

    public IReadOnlyList<ReservaResumen> Reservas { get; private set; } = [];

    public async Task OnGetAsync(CancellationToken ct) => Reservas = await _reservas.ListarAsync(null, ct);

    public async Task<IActionResult> OnPostConfirmarAsync(long id, CancellationToken ct)
    {
        var resultado = await IntentarAsync(async () =>
        {
            await _reservas.ConfirmarAsync(id, ct);
            Exito($"Reserva {id} confirmada.");
        });
        return resultado ?? RedirectToPage();
    }

    public async Task<IActionResult> OnPostCancelarAsync(long id, CancellationToken ct)
    {
        var resultado = await IntentarAsync(async () =>
        {
            await _reservas.CancelarAsync(id, ct);
            Exito($"Reserva {id} cancelada. Sus asientos quedaron libres.");
        });
        return resultado ?? RedirectToPage();
    }
}
