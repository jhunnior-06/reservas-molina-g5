using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Web.Pages.Supervision;

public class IndexModel : PageModel
{
    private readonly SupervisionService _supervision;

    public IndexModel(SupervisionService supervision) => _supervision = supervision;

    public IReadOnlyList<OcupacionSalida> Ocupacion { get; private set; } = [];

    public async Task OnGetAsync(CancellationToken ct) => Ocupacion = await _supervision.ListarOcupacionAsync(ct);
}
