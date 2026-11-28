using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Web.Infraestructura;

/// <summary>Abre la sesión (cookie cifrada) con el nombre de usuario y su perfil.</summary>
public static class Sesion
{
    public static Task IniciarAsync(HttpContext contexto, string usuario, Perfil perfil)
    {
        var claims = new[]
        {
            new Claim(ClaimTypes.Name, usuario),
            new Claim(ClaimTypes.Role, perfil.ToString())
        };
        var identidad = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);
        return contexto.SignInAsync(CookieAuthenticationDefaults.AuthenticationScheme, new ClaimsPrincipal(identidad));
    }
}
