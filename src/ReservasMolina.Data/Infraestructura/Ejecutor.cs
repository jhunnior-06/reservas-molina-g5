using System.Data;
using Microsoft.Data.SqlClient;

namespace ReservasMolina.Data.Infraestructura;

/// <summary>Ayudas para crear comandos parametrizados y leer resultados sin repetir código.</summary>
internal static class Ejecutor
{
    public static SqlCommand Procedimiento(SqlConnection conexion, string nombre) =>
        new(nombre, conexion) { CommandType = CommandType.StoredProcedure, CommandTimeout = 30 };

    public static SqlCommand Consulta(SqlConnection conexion, string sql) =>
        new(sql, conexion) { CommandType = CommandType.Text, CommandTimeout = 30 };

    public static SqlParameter Agregar(this SqlCommand cmd, string nombre, SqlDbType tipo, object? valor, int tamano = 0)
    {
        var p = tamano > 0 ? new SqlParameter(nombre, tipo, tamano) : new SqlParameter(nombre, tipo);
        p.Value = valor ?? DBNull.Value;
        cmd.Parameters.Add(p);
        return p;
    }

    public static SqlParameter Salida(this SqlCommand cmd, string nombre, SqlDbType tipo)
    {
        var p = new SqlParameter(nombre, tipo) { Direction = ParameterDirection.Output };
        cmd.Parameters.Add(p);
        return p;
    }

    public static string Texto(this SqlDataReader r, string columna) =>
        r.IsDBNull(r.GetOrdinal(columna)) ? string.Empty : Convert.ToString(r[columna])!;

    public static string? TextoONulo(this SqlDataReader r, string columna) =>
        r.IsDBNull(r.GetOrdinal(columna)) ? null : Convert.ToString(r[columna]);

    public static int Entero(this SqlDataReader r, string columna) => Convert.ToInt32(r[columna]);

    public static decimal Monto(this SqlDataReader r, string columna) =>
        r[columna] is DBNull ? 0m : Convert.ToDecimal(r[columna]);

    public static int? EnteroONulo(this SqlDataReader r, string columna) =>
        r.IsDBNull(r.GetOrdinal(columna)) ? null : Convert.ToInt32(r[columna]);

    public static long? LargoONulo(this SqlDataReader r, string columna) =>
        r.IsDBNull(r.GetOrdinal(columna)) ? null : Convert.ToInt64(r[columna]);

    public static DateTime FechaUtc(this SqlDataReader r, string columna) =>
        DateTime.SpecifyKind(r.GetDateTime(r.GetOrdinal(columna)), DateTimeKind.Utc);

    public static DateTime? FechaUtcONula(this SqlDataReader r, string columna) =>
        r.IsDBNull(r.GetOrdinal(columna)) ? null : r.FechaUtc(columna);

    public static bool TieneColumna(this SqlDataReader r, string columna)
    {
        for (var i = 0; i < r.FieldCount; i++)
            if (string.Equals(r.GetName(i), columna, StringComparison.OrdinalIgnoreCase)) return true;
        return false;
    }
}

/// <summary>Ejecuta una operación y traduce los errores de SQL Server.</summary>
internal static class Protegido
{
    public static async Task<T> EjecutarAsync<T>(Func<Task<T>> operacion)
    {
        try
        {
            return await operacion();
        }
        catch (SqlException ex) when (ErroresSql.TryTraducir(ex, out var traducida))
        {
            throw traducida;
        }
    }

    public static Task EjecutarAsync(Func<Task> operacion) =>
        EjecutarAsync<bool>(async () =>
        {
            await operacion();
            return true;
        });
}
