using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Pasajeros;

public class EditarModel : PaginaBase
{
    private readonly PasajeroService _pasajeros;

    public EditarModel(PasajeroService pasajeros) => _pasajeros = pasajeros;

    [BindProperty]
    public FormularioPasajero Formulario { get; set; } = new();

    public string? MensajeError { get; private set; }

    public bool EsNuevo => RouteData.Values["id"] is null;

    public async Task<IActionResult> OnGetAsync(int? id, CancellationToken ct)
    {
        if (id is null) return Page();

        var pasajero = await _pasajeros.ObtenerAsync(id.Value, ct);
        if (pasajero is null) return NotFound();

        Formulario = new FormularioPasajero { Codigo = pasajero.Codigo, Nombre = pasajero.Nombre };
        return Page();
    }

    public async Task<IActionResult> OnPostAsync(int? id, CancellationToken ct)
    {
        if (!ModelState.IsValid) return Page();

        var resultado = await IntentarAsync(async () =>
        {
            if (id is null)
                await _pasajeros.CrearAsync(Formulario.Codigo, Formulario.Nombre, ct);
            else
                await _pasajeros.EditarAsync(id.Value, Formulario.Codigo, Formulario.Nombre, ct);
            Exito("Pasajero guardado.");
        });
        if (resultado is not null) return resultado;

        if (TempData.Peek(ClaveError) is string error)
        {
            MensajeError = error;
            TempData.Remove(ClaveError);
            return Page();
        }
        return RedirectToPage("./Index");
    }

    public sealed class FormularioPasajero
    {
        [Required(ErrorMessage = "Ingrese el código.")]
        [StringLength(20)]
        public string Codigo { get; set; } = string.Empty;

        [Required(ErrorMessage = "Ingrese el nombre.")]
        [StringLength(100, MinimumLength = 3, ErrorMessage = "El nombre debe tener entre 3 y 100 caracteres.")]
        public string Nombre { get; set; } = string.Empty;
    }
}
