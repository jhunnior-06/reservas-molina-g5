using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using ReservasMolina.Core.Errores;

namespace ReservasMolina.Web.Infraestructura;

/// <summary>Base de las páginas: mensajes al usuario y traducción de errores de negocio.</summary>
public abstract class PaginaBase : PageModel
{
    protected const string ClaveExito = "Exito";
    protected const string ClaveError = "Error";

    protected void Exito(string mensaje) => TempData[ClaveExito] = mensaje;

    protected void Error(string mensaje) => TempData[ClaveError] = mensaje;

    /// <summary>Ejecuta una acción y convierte los errores esperados en mensajes para el usuario.</summary>
    protected async Task<IActionResult?> IntentarAsync(Func<Task> accion)
    {
        try
        {
            await accion();
            return null;
        }
        catch (AccesoDenegadoException)
        {
            return Forbid();
        }
        catch (AsientoNoDisponibleException)
        {
            Error("Otro usuario acaba de tomar uno de esos asientos. El mapa se actualizó: elija otro asiento.");
        }
        catch (ReglaNegocioException ex)
        {
            Error(ex.Message);
        }
        catch (DeadlockException)
        {
            Error("El sistema estaba muy ocupado y la operación no se completó tras varios intentos. Vuelva a intentarlo.");
        }
        return null;
    }
}
