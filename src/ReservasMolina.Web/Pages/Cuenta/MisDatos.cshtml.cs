using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Cuenta;

/// <summary>"Mis datos": el cliente completa o corrige su información personal.</summary>
public class MisDatosModel : PaginaBase
{
    private readonly ClienteService _clientes;

    public MisDatosModel(ClienteService clientes) => _clientes = clientes;

    [BindProperty]
    public FormularioDatos Formulario { get; set; } = new();

    public string Usuario { get; private set; } = string.Empty;

    public string? MensajeError { get; private set; }

    public async Task<IActionResult> OnGetAsync(CancellationToken ct)
    {
        var datos = await _clientes.ObtenerAsync(ct);
        if (datos is null) return Forbid();

        Usuario = datos.Usuario;
        Formulario = new FormularioDatos
        {
            Apellidos = datos.Apellidos,
            Nombres = datos.Nombres,
            Correo = datos.Correo,
            TipoDocumento = datos.TipoDocumento ?? TiposDocumento.Dni,
            NumeroDocumento = datos.NumeroDocumento,
            Telefono = datos.Telefono,
            Edad = datos.Edad
        };
        return Page();
    }

    public async Task<IActionResult> OnPostAsync(CancellationToken ct)
    {
        Usuario = User.Identity?.Name ?? string.Empty;
        if (!ModelState.IsValid) return Page();

        var resultado = await IntentarAsync(async () =>
        {
            await _clientes.ActualizarAsync(new DatosCliente(
                Usuario, Formulario.Apellidos, Formulario.Nombres, Formulario.Correo, Formulario.TipoDocumento,
                Formulario.NumeroDocumento, Formulario.Telefono, Formulario.Edad), ct);
            Exito("Tus datos se guardaron correctamente.");
        });
        if (resultado is not null) return resultado;

        if (TempData.Peek(ClaveError) is string error)
        {
            MensajeError = error;
            TempData.Remove(ClaveError);
            return Page();
        }
        return RedirectToPage();
    }

    public sealed class FormularioDatos
    {
        [Required(ErrorMessage = "Escriba sus apellidos.")]
        [StringLength(100)]
        public string Apellidos { get; set; } = string.Empty;

        [Required(ErrorMessage = "Escriba sus nombres.")]
        [StringLength(100)]
        public string Nombres { get; set; } = string.Empty;

        [Required(ErrorMessage = "Escriba su correo.")]
        [EmailAddress(ErrorMessage = "Correo no válido.")]
        [StringLength(120)]
        public string Correo { get; set; } = string.Empty;

        [Required(ErrorMessage = "Elija el tipo de documento.")]
        public string? TipoDocumento { get; set; } = TiposDocumento.Dni;

        [Required(ErrorMessage = "Escriba el número de documento.")]
        [StringLength(15)]
        public string? NumeroDocumento { get; set; }

        [StringLength(20)]
        public string? Telefono { get; set; }

        [Required(ErrorMessage = "Escriba su edad.")]
        [Range(0, 120, ErrorMessage = "La edad debe estar entre 0 y 120 años.")]
        public int? Edad { get; set; }
    }
}
