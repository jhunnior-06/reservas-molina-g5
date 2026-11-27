using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Servicios;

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

        var claims = new[]
        {
            new Claim(ClaimTypes.Name, resultado.Usuario),
            new Claim(ClaimTypes.Role, resultado.Perfil.Value.ToString())
        };
        var identidad = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);

        await HttpContext.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, new ClaimsPrincipal(identidad));

        return LocalRedirect(Url.IsLocalUrl(ReturnUrl) ? ReturnUrl! : "/");
    }

    public sealed class EntradaIngreso
    {
        [Required(ErrorMessage = "Ingrese su usuario.")]
        [StringLength(50)]
        public string Usuario { get; set; } = string.Empty;

        [Required(ErrorMessage = "Ingrese su clave.")]
        [DataType(DataType.Password)]
        public string Clave { get; set; } = string.Empty;
    }
}
