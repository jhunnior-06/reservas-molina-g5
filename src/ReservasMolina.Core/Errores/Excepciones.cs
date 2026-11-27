namespace ReservasMolina.Core.Errores;

/// <summary>
/// Regla de negocio rechazada por SQL Server (errores 50000–50999 lanzados con THROW
/// en los procedimientos almacenados) o por la validación de la capa de negocio.
/// </summary>
public class ReglaNegocioException : Exception
{
    public ReglaNegocioException(int codigo, string mensaje) : base(mensaje) => Codigo = codigo;

    public int Codigo { get; }
}

/// <summary>Conflicto de concurrencia: otro usuario obtuvo el asiento primero (error 50001).</summary>
public sealed class AsientoNoDisponibleException : ReglaNegocioException
{
    public const int CodigoSql = 50001;

    public AsientoNoDisponibleException(string mensaje) : base(CodigoSql, mensaje) { }
}

/// <summary>Datos de entrada inválidos detectados antes de llegar a la base de datos.</summary>
public sealed class ValidacionException : ReglaNegocioException
{
    public ValidacionException(string mensaje) : base(0, mensaje) { }
}

/// <summary>La transacción fue elegida como víctima de un interbloqueo (error 1205). Se puede reintentar.</summary>
public sealed class DeadlockException : Exception
{
    public DeadlockException(string mensaje, Exception? interna = null) : base(mensaje, interna) { }
}

/// <summary>SQL Server denegó el permiso (errores 229, 230, 262): el perfil no tiene acceso al objeto.</summary>
public sealed class AccesoDenegadoException : Exception
{
    public AccesoDenegadoException(string mensaje, Exception? interna = null) : base(mensaje, interna) { }
}
