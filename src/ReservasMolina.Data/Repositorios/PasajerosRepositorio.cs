using System.Data;
using Microsoft.Data.SqlClient;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Data.Infraestructura;

namespace ReservasMolina.Data.Repositorios;

/// <summary>CRUD de pasajeros mediante venta.usp_GestionarPasajero (solo Boletería tiene permiso).</summary>
public sealed class PasajerosRepositorio : IPasajerosRepositorio
{
    private readonly FabricaConexiones _fabrica;

    public PasajerosRepositorio(FabricaConexiones fabrica) => _fabrica = fabrica;

    public Task<IReadOnlyList<PasajeroOpcion>> ListarOpcionesAsync(CancellationToken ct) =>
        Protegido.EjecutarAsync<IReadOnlyList<PasajeroOpcion>>(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Consulta(cn,
                "SELECT PasajeroId, CodigoDemo FROM venta.v_PasajerosActivos ORDER BY CodigoDemo;");

            var lista = new List<PasajeroOpcion>();
            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
                lista.Add(new PasajeroOpcion(r.Entero("PasajeroId"), r.Texto("CodigoDemo")));
            return lista;
        });

    public Task<IReadOnlyList<AsientoPasajero>> ListarAsientosAsync(CancellationToken ct) =>
        Protegido.EjecutarAsync<IReadOnlyList<AsientoPasajero>>(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "venta.usp_ListarAsientosPasajeros");

            var lista = new List<AsientoPasajero>();
            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
            {
                lista.Add(new AsientoPasajero(
                    r.Entero("PasajeroId"), Convert.ToInt64(r["ReservaId"]), r.Texto("Ruta"), r.FechaUtc("SaleUtc"),
                    Convert.ToInt16(r["NumeroAsiento"]), Convert.ToInt32(r["Piso"]), r.Texto("Estado")));
            }
            return lista;
        });

    public Task<IReadOnlyList<Pasajero>> ListarAsync(string? buscar, CancellationToken ct) =>
        ConsultarAsync(null, buscar, ct);

    public async Task<Pasajero?> ObtenerAsync(int pasajeroId, CancellationToken ct) =>
        (await ConsultarAsync(pasajeroId, null, ct)).FirstOrDefault();

    public Task<int> CrearAsync(DatosPasajero datos, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Comando(cn, "ALTA", null, datos.Codigo, datos, out var id);
            await cmd.ExecuteNonQueryAsync(ct);
            return Convert.ToInt32(id.Value);
        });

    public Task EditarAsync(int pasajeroId, DatosPasajero datos, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Comando(cn, "EDITAR", pasajeroId, datos.Codigo, datos, out _);
            await cmd.ExecuteNonQueryAsync(ct);
        });

    public Task DesactivarAsync(int pasajeroId, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Comando(cn, "DESACTIVAR", pasajeroId, null, null, out _);
            await cmd.ExecuteNonQueryAsync(ct);
        });

    private Task<IReadOnlyList<Pasajero>> ConsultarAsync(int? pasajeroId, string? buscar, CancellationToken ct) =>
        Protegido.EjecutarAsync<IReadOnlyList<Pasajero>>(async () =>
        {
            await using var cn = await _fabrica.AbrirDelPerfilAsync(ct);
            await using var cmd = Comando(cn, "CONSULTAR", pasajeroId, buscar, null, out _);

            var lista = new List<Pasajero>();
            await using var r = await cmd.ExecuteReaderAsync(ct);
            while (await r.ReadAsync(ct))
            {
                var nacimiento = r.IsDBNull(r.GetOrdinal("FechaNacimiento"))
                    ? (DateOnly?)null
                    : DateOnly.FromDateTime(Convert.ToDateTime(r["FechaNacimiento"]));
                lista.Add(new Pasajero(
                    r.Entero("PasajeroId"), r.Texto("CodigoDemo"), r.Texto("Nombre"), r.TextoONulo("Apellidos"),
                    r.TextoONulo("TipoDocumento"), r.TextoONulo("NumeroDocumento"), r.TextoONulo("Telefono"),
                    nacimiento, Convert.ToBoolean(r["Activo"])));
            }
            return lista;
        });

    /// <summary>En CONSULTAR, <paramref name="codigo"/> es el texto de búsqueda (código o documento).</summary>
    private static SqlCommand Comando(SqlConnection cn, string accion, int? pasajeroId, string? codigo, DatosPasajero? datos,
                                      out SqlParameter idParametro)
    {
        var cmd = Ejecutor.Procedimiento(cn, "venta.usp_GestionarPasajero");
        cmd.Agregar("@Accion", SqlDbType.VarChar, accion, 10);
        idParametro = cmd.Agregar("@PasajeroId", SqlDbType.Int, pasajeroId);
        idParametro.Direction = ParameterDirection.InputOutput;
        cmd.Agregar("@CodigoDemo", SqlDbType.NVarChar, codigo, 20);
        if (datos is not null)
        {
            cmd.Agregar("@Nombre", SqlDbType.NVarChar, datos.Nombres, 100);
            cmd.Agregar("@Apellidos", SqlDbType.NVarChar, datos.Apellidos, 100);
            cmd.Agregar("@TipoDocumento", SqlDbType.VarChar, datos.TipoDocumento, 3);
            cmd.Agregar("@NumeroDocumento", SqlDbType.VarChar, datos.NumeroDocumento, 12);
            cmd.Agregar("@Telefono", SqlDbType.VarChar, datos.Telefono, 16);
            cmd.Agregar("@FechaNacimiento", SqlDbType.Date, datos.FechaNacimiento.ToDateTime(TimeOnly.MinValue));
        }
        return cmd;
    }
}
