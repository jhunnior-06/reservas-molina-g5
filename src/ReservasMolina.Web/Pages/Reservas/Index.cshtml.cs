using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Comun;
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

    /// <summary>Pago simulado de una retención: total o adelanto. Los montos los calcula la base.</summary>
    public async Task<IActionResult> OnPostPagarAsync(long id, ModalidadPago modalidad, CancellationToken ct)
    {
        var resultado = await IntentarAsync(async () =>
        {
            await _reservas.PagarAsync(id, modalidad, ct);
            Exito(modalidad == ModalidadPago.Adelanto
                ? $"Reserva {id} separada con adelanto. Pague el saldo en boletería hasta 2 horas antes de la salida."
                : $"Reserva {id} pagada. ¡Buen viaje!");
        });
        return resultado ?? RedirectToPage();
    }

    public async Task<IActionResult> OnPostCobrarSaldoAsync(long id, CancellationToken ct)
    {
        var resultado = await IntentarAsync(async () =>
        {
            var saldo = await _reservas.CobrarSaldoAsync(id, ct);
            Exito($"Saldo de {Moneda.Soles(saldo)} cobrado. La reserva {id} quedó pagada.");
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
