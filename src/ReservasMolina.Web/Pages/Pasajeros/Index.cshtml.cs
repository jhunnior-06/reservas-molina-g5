using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Pasajeros;

public class IndexModel : PaginaBase
{
    private readonly PasajeroService _pasajeros;

    public IndexModel(PasajeroService pasajeros) => _pasajeros = pasajeros;

    [BindProperty(SupportsGet = true)]
    public string? Codigo { get; set; }

    public IReadOnlyList<Pasajero> Pasajeros { get; private set; } = [];

    public async Task OnGetAsync(CancellationToken ct) => Pasajeros = await _pasajeros.ListarAsync(Codigo, ct);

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
