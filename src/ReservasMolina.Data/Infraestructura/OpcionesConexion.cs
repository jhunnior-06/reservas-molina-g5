namespace ReservasMolina.Data.Infraestructura;

/// <summary>Tipo de conexión: cada una usa un usuario de SQL Server distinto (mínimo privilegio).</summary>
public enum TipoConexion
{
    Autenticacion,
    Boleteria,
    Web,
    Supervision,
    Laboratorio,
    Tareas
}

/// <summary>
/// Cadenas de conexión, leídas de la sección "ConnectionStrings". En producción vienen de
/// variables de entorno (por ejemplo ConnectionStrings__Web) y nunca se guardan en el repositorio.
/// </summary>
public sealed class OpcionesConexion
{
    public string? Autenticacion { get; set; }
    public string? Boleteria { get; set; }
    public string? Web { get; set; }
    public string? Supervision { get; set; }
    public string? Laboratorio { get; set; }
    public string? Tareas { get; set; }

    public string Obtener(TipoConexion tipo)
    {
        var valor = tipo switch
        {
            TipoConexion.Autenticacion => Autenticacion,
            TipoConexion.Boleteria => Boleteria,
            TipoConexion.Web => Web,
            TipoConexion.Supervision => Supervision,
            TipoConexion.Laboratorio => Laboratorio,
            TipoConexion.Tareas => Tareas,
            _ => null
        };

        return string.IsNullOrWhiteSpace(valor)
            ? throw new InvalidOperationException($"Falta configurar la cadena de conexión 'ConnectionStrings:{tipo}'.")
            : valor;
    }

    public IEnumerable<TipoConexion> Faltantes() =>
        Enum.GetValues<TipoConexion>().Where(t =>
        {
            try { Obtener(t); return false; }
            catch (InvalidOperationException) { return true; }
        });
}
