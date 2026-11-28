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
            NombreCompleto = datos.NombreCompleto,
            Correo = datos.Correo,
            TipoDocumento = datos.TipoDocumento,
            NumeroDocumento = datos.NumeroDocumento,
            Telefono = datos.Telefono,
            FechaNacimiento = datos.FechaNacimiento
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
                Usuario, Formulario.NombreCompleto, Formulario.Correo, Formulario.TipoDocumento,
                Formulario.NumeroDocumento, Formulario.Telefono, Formulario.FechaNacimiento), ct);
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
        [Required(ErrorMessage = "Escriba su nombre completo.")]
        [StringLength(100, MinimumLength = 3, ErrorMessage = "Entre 3 y 100 caracteres.")]
        public string NombreCompleto { get; set; } = string.Empty;

        [Required(ErrorMessage = "Escriba su correo.")]
        [EmailAddress(ErrorMessage = "Correo no válido.")]
        [StringLength(120)]
        public string Correo { get; set; } = string.Empty;

        public string? TipoDocumento { get; set; }

        [StringLength(12)]
        public string? NumeroDocumento { get; set; }

        [StringLength(15)]
        public string? Telefono { get; set; }

        [DataType(DataType.Date)]
        public DateOnly? FechaNacimiento { get; set; }
    }
}
