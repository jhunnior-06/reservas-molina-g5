using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Web.Infraestructura;

/// <summary>Obtiene el usuario y el perfil desde la cookie de autenticación.</summary>
public sealed class UsuarioActualHttp : IUsuarioActual
{
    private readonly IHttpContextAccessor _contexto;

    public UsuarioActualHttp(IHttpContextAccessor contexto) => _contexto = contexto;

    public string? Usuario
    {
        get
        {
            var usuario = _contexto.HttpContext?.User;
            return usuario?.Identity?.IsAuthenticated == true ? usuario.Identity.Name : null;
        }
    }

    public Perfil? Perfil
    {
        get
        {
            var usuario = _contexto.HttpContext?.User;
            if (usuario?.Identity?.IsAuthenticated != true) return null;

            foreach (var perfil in Enum.GetValues<Perfil>())
                if (usuario.IsInRole(perfil.ToString())) return perfil;

            return null;
        }
    }
}
