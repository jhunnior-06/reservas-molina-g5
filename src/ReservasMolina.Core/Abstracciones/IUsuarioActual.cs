using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Core.Abstracciones;

/// <summary>Usuario autenticado en la aplicación (null si es anónimo).</summary>
public interface IUsuarioActual
{
    string? Usuario { get; }

    Perfil? Perfil { get; }
}
