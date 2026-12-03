using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Cuenta;

/// <summary>Crear una cuenta de cliente web. Al terminar, la sesión queda abierta.</summary>
public class RegistrarModel : PageModel
{
    private readonly AutenticacionService _autenticacion;

    public RegistrarModel(AutenticacionService autenticacion) => _autenticacion = autenticacion;

    [BindProperty]
    public FormularioRegistro Formulario { get; set; } = new();

    public string? MensajeError { get; private set; }

    public IActionResult OnGet() =>
        User.Identity?.IsAuthenticated == true ? RedirectToPage("/Index") : Page();

    public async Task<IActionResult> OnPostAsync(CancellationToken ct)
    {
        if (!ModelState.IsValid) return Page();

        try
        {
            var resultado = await _autenticacion.RegistrarClienteAsync(new NuevoCliente(
                Formulario.Usuario, Formulario.Apellidos, Formulario.Nombres, Formulario.Correo,
                Formulario.Clave, Formulario.ConfirmarClave), ct);

            await Sesion.IniciarAsync(HttpContext, resultado.Usuario!, Perfil.Web);
            TempData["Exito"] = $"¡Bienvenido, {Formulario.Nombres.Trim()}! Tu cuenta fue creada. Completa tus datos para agilizar tus reservas.";
            return RedirectToPage("/Cuenta/MisDatos");
        }
        catch (ReglaNegocioException ex)
        {
            MensajeError = ex.Message;
            return Page();
        }
    }

    public sealed class FormularioRegistro
    {
        [Required(ErrorMessage = "Escriba sus apellidos.")]
        [StringLength(100)]
        [Display(Name = "Apellidos")]
        public string Apellidos { get; set; } = string.Empty;

        [Required(ErrorMessage = "Escriba sus nombres.")]
        [StringLength(100)]
        [Display(Name = "Nombres")]
        public string Nombres { get; set; } = string.Empty;

        [Required(ErrorMessage = "Escriba su correo.")]
        [EmailAddress(ErrorMessage = "Correo no válido.")]
        [StringLength(120)]
        [Display(Name = "Correo electrónico")]
        public string Correo { get; set; } = string.Empty;

        [Required(ErrorMessage = "Elija un nombre de usuario.")]
        [RegularExpression("^[a-zA-Z0-9._]{4,30}$", ErrorMessage = "Entre 4 y 30 caracteres: letras, números, punto o guion bajo.")]
        [Display(Name = "Usuario")]
        public string Usuario { get; set; } = string.Empty;

        [Required(ErrorMessage = "Escriba una contraseña.")]
        [StringLength(128, MinimumLength = 8, ErrorMessage = "Mínimo 8 caracteres.")]
        [DataType(DataType.Password)]
        [Display(Name = "Contraseña")]
        public string Clave { get; set; } = string.Empty;

        [Required(ErrorMessage = "Repita la contraseña.")]
        [Compare(nameof(Clave), ErrorMessage = "Las contraseñas no coinciden.")]
        [DataType(DataType.Password)]
        [Display(Name = "Repetir contraseña")]
        public string ConfirmarClave { get; set; } = string.Empty;
    }
}
