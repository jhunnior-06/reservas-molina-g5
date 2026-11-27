namespace ReservasMolina.Core.Modelos;

/// <summary>Perfiles de usuario del sistema. Cada uno corresponde a un rol de SQL Server.</summary>
public enum Perfil
{
    Boleteria,
    Web,
    Supervision
}

public static class PerfilExtensiones
{
    /// <summary>Código con el que el perfil se guarda en seg.UsuarioApp.</summary>
    public static string ACodigo(this Perfil perfil) => perfil switch
    {
        Perfil.Boleteria => "BOLETERIA",
        Perfil.Web => "WEB",
        Perfil.Supervision => "SUPERVISION",
        _ => throw new ArgumentOutOfRangeException(nameof(perfil))
    };

    public static Perfil DesdeCodigo(string codigo) => codigo.Trim().ToUpperInvariant() switch
    {
        "BOLETERIA" => Perfil.Boleteria,
        "WEB" => Perfil.Web,
        "SUPERVISION" => Perfil.Supervision,
        _ => throw new ArgumentException($"Perfil desconocido: {codigo}", nameof(codigo))
    };

    public static string Nombre(this Perfil perfil) => perfil switch
    {
        Perfil.Boleteria => "Boletería",
        Perfil.Web => "Cliente web",
        Perfil.Supervision => "Supervisión",
        _ => perfil.ToString()
    };
}
