using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Web.Pages.Salidas;

public class IndexModel : PageModel
{
    private readonly SalidaService _salidas;

    public IndexModel(SalidaService salidas) => _salidas = salidas;

    [BindProperty(SupportsGet = true)]
    public DateOnly? Fecha { get; set; }

    public IReadOnlyList<SalidaResumen> Salidas { get; private set; } = [];

    public async Task OnGetAsync(CancellationToken ct) => Salidas = await _salidas.ListarAsync(Fecha, ct);
}
