using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Modelos;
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

        var p = await _pasajeros.ObtenerAsync(id.Value, ct);
        if (p is null) return NotFound();

        Formulario = new FormularioPasajero
        {
            Codigo = p.Codigo,
            Apellidos = p.Apellidos ?? string.Empty,
            Nombres = p.Nombres,
            TipoDocumento = p.TipoDocumento ?? TiposDocumento.Dni,
            NumeroDocumento = p.NumeroDocumento ?? string.Empty,
            Telefono = p.Telefono,
            Edad = p.Edad
        };
        return Page();
    }

    public async Task<IActionResult> OnPostAsync(int? id, CancellationToken ct)
    {
        if (!ModelState.IsValid) return Page();

        var resultado = await IntentarAsync(async () =>
        {
            var datos = Formulario.ADatos();
            if (id is null)
                await _pasajeros.CrearAsync(datos, ct);
            else
                await _pasajeros.EditarAsync(id.Value, datos, ct);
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
        [StringLength(20)]
        public string? Codigo { get; set; }

        [Required(ErrorMessage = "Ingrese los apellidos.")]
        [StringLength(100)]
        public string Apellidos { get; set; } = string.Empty;

        [Required(ErrorMessage = "Ingrese los nombres.")]
        [StringLength(100)]
        public string Nombres { get; set; } = string.Empty;

        [Required(ErrorMessage = "Elija el tipo de documento.")]
        public string TipoDocumento { get; set; } = TiposDocumento.Dni;

        [Required(ErrorMessage = "Ingrese el número de documento.")]
        [StringLength(15)]
        public string NumeroDocumento { get; set; } = string.Empty;

        [StringLength(20)]
        public string? Telefono { get; set; }

        [Required(ErrorMessage = "Ingrese la edad.")]
        [Range(0, 120, ErrorMessage = "La edad debe estar entre 0 y 120 años.")]
        public int? Edad { get; set; }

        public DatosPasajero ADatos() =>
            new(Codigo, Apellidos, Nombres, TipoDocumento, NumeroDocumento, Telefono, Edad ?? -1);
    }
}
