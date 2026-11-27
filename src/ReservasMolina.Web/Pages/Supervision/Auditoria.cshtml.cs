using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Comun;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Web.Pages.Supervision;

public class AuditoriaModel : PageModel
{
    private readonly SupervisionService _supervision;

    public AuditoriaModel(SupervisionService supervision) => _supervision = supervision;

    [BindProperty(SupportsGet = true)]
    public int? SalidaId { get; set; }

    [BindProperty(SupportsGet = true)]
    public DateOnly? Desde { get; set; }

    [BindProperty(SupportsGet = true)]
    public DateOnly? Hasta { get; set; }

    public IReadOnlyList<EventoAuditoria> Eventos { get; private set; } = [];

    public async Task OnGetAsync(CancellationToken ct) => Eventos = await _supervision.ListarAuditoriaAsync(Filtro(), ct);

    /// <summary>Reporte exportable: mismo filtro que la tabla, en CSV.</summary>
    public async Task<IActionResult> OnGetCsvAsync(CancellationToken ct)
    {
        var eventos = await _supervision.ListarAuditoriaAsync(Filtro(), ct);
        var contenido = SupervisionService.GenerarCsvAuditoria(eventos);
        return File(contenido, "text/csv; charset=utf-8", $"auditoria_{DateTime.UtcNow:yyyyMMdd_HHmm}.csv");
    }

    private FiltroAuditoria Filtro() => new(
        SalidaId,
        Desde is { } d ? HoraLima.DiaEnUtc(d).DesdeUtc : null,
        Hasta is { } h ? HoraLima.DiaEnUtc(h).HastaUtc : null);
}
