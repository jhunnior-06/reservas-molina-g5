using Microsoft.Data.SqlClient;
using ReservasMolina.Core.Errores;

namespace ReservasMolina.Data.Infraestructura;

/// <summary>Traduce los errores de SQL Server a excepciones que entiende la capa de negocio.</summary>
public static class ErroresSql
{
    public const int Deadlock = 1205;

    public static bool TryTraducir(SqlException ex, out Exception traducida)
    {
        traducida = ex.Number switch
        {
            Deadlock => new DeadlockException("La operación fue elegida como víctima de un interbloqueo.", ex),
            AsientoNoDisponibleException.CodigoSql => new AsientoNoDisponibleException(ex.Message),
            >= 50000 and < 51000 => new ReglaNegocioException(ex.Number, ex.Message),
            229 or 230 or 262 => new AccesoDenegadoException("Su perfil no tiene permiso para esta operación.", ex),
            2601 or 2627 => new ReglaNegocioException(ex.Number, "Ya existe un registro con ese mismo valor (por ejemplo, el código del pasajero)."),
            547 => new ReglaNegocioException(ex.Number, "Los datos no cumplen una regla de integridad de la base de datos."),
            _ => ex
        };
        return !ReferenceEquals(traducida, ex);
    }
}
