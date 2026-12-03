using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Reservas;

/// <summary>Vista previa del boleto de una reserva y descarga en PDF (Boletería y cliente web).</summary>
public class BoletoModel : PaginaBase
{
    private readonly ReservaService _reservas;

    public BoletoModel(ReservaService reservas) => _reservas = reservas;

    public Boleto? Boleto { get; private set; }

    public async Task<IActionResult> OnGetAsync(long id, CancellationToken ct)
    {
        Boleto = await _reservas.ObtenerBoletoAsync(id, ct);
        if (Boleto is null)
        {
            Error($"No se encontró la reserva {id}.");
            return RedirectToPage("./Index");
        }
        return Page();
    }
}
