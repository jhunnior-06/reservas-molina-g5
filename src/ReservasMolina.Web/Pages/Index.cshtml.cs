using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Web.Pages;

/// <summary>Página de inicio: envía a cada perfil a su pantalla principal.</summary>
public class IndexModel : PageModel
{
    public IActionResult OnGet() =>
        User.IsInRole(nameof(Perfil.Supervision))
            ? RedirectToPage("/Supervision/Index")
            : RedirectToPage("/Salidas/Index");
}
