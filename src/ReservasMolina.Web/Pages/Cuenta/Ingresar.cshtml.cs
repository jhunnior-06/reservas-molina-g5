using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Servicios;
using ReservasMolina.Web.Infraestructura;

namespace ReservasMolina.Web.Pages.Cuenta;

public class IngresarModel : PageModel
{
    private readonly AutenticacionService _autenticacion;

    public IngresarModel(AutenticacionService autenticacion) => _autenticacion = autenticacion;

    [BindProperty]
    public EntradaIngreso Entrada { get; set; } = new();

    [BindProperty(SupportsGet = true)]
    public string? ReturnUrl { get; set; }

    public string? MensajeError { get; private set; }

    public void OnGet()
    {
    }

    public async Task<IActionResult> OnPostAsync(CancellationToken ct)
    {
        if (!ModelState.IsValid) return Page();

        var resultado = await _autenticacion.ValidarAsync(Entrada.Usuario, Entrada.Clave, ct);
        if (!resultado.Exitoso || resultado.Usuario is null || resultado.Perfil is null)
        {
            MensajeError = resultado.Mensaje;
            return Page();
        }

        await Sesion.IniciarAsync(HttpContext, resultado.Usuario, resultado.Perfil.Value);

        return LocalRedirect(Url.IsLocalUrl(ReturnUrl) ? ReturnUrl! : "/");
    }

    public sealed class EntradaIngreso
    {
        [Required(ErrorMessage = "Ingrese su usuario.")]
        [StringLength(50)]
        public string Usuario { get; set; } = string.Empty;

        [Required(ErrorMessage = "Ingrese su contraseña.")]
        [DataType(DataType.Password)]
        public string Clave { get; set; } = string.Empty;
    }
}
