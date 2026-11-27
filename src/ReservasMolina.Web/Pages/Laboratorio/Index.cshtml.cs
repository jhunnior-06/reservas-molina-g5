using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Laboratorio;

public class IndexModel : PaginaBase
{
    private readonly LaboratorioService _laboratorio;

    public IndexModel(LaboratorioService laboratorio) => _laboratorio = laboratorio;

    public ResultadoEscenario? Resultado { get; private set; }

    public void OnGet()
    {
    }

    public async Task<IActionResult> OnPostMismoAsientoAsync(CancellationToken ct) =>
        await EjecutarAsync(async () => Resultado = await _laboratorio.MismoAsientoAsync(ct));

    public async Task<IActionResult> OnPostAislamientoAsync(CancellationToken ct) =>
        await EjecutarAsync(async () => Resultado = await _laboratorio.AislamientoAsync(ct));

    public async Task<IActionResult> OnPostDeadlockAsync(CancellationToken ct) =>
        await EjecutarAsync(async () => Resultado = await _laboratorio.DeadlockAsync(ordenFijo: false, ct));

    public async Task<IActionResult> OnPostOrdenFijoAsync(CancellationToken ct) =>
        await EjecutarAsync(async () => Resultado = await _laboratorio.DeadlockAsync(ordenFijo: true, ct));

    public async Task<IActionResult> OnPostReiniciarAsync(CancellationToken ct)
    {
        var resultado = await IntentarAsync(async () =>
        {
            await _laboratorio.ReiniciarAsync(ct);
            Exito("Asientos del laboratorio liberados.");
        });
        return resultado ?? RedirectToPage();
    }

    private async Task<IActionResult> EjecutarAsync(Func<Task> escenario) =>
        await IntentarAsync(escenario) ?? Page();
}
