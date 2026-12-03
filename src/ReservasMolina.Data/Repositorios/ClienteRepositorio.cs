using System.Data;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Data.Infraestructura;

namespace ReservasMolina.Data.Repositorios;

/// <summary>
/// "Mis datos" con el usuario técnico app_web. Los procedimientos toman la identidad del
/// SESSION_CONTEXT, así cada cliente solo lee y cambia su propia cuenta.
/// </summary>
public sealed class ClienteRepositorio : IClienteRepositorio
{
    private readonly FabricaConexiones _fabrica;

    public ClienteRepositorio(FabricaConexiones fabrica) => _fabrica = fabrica;

    public Task<DatosCliente?> ObtenerMisDatosAsync(CancellationToken ct) =>
        Protegido.EjecutarAsync<DatosCliente?>(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Web, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "seg.usp_ObtenerMisDatos");

            await using var r = await cmd.ExecuteReaderAsync(ct);
            if (!await r.ReadAsync(ct)) return null;

            return new DatosCliente(
                r.Texto("Usuario"), r.TextoONulo("Apellidos") ?? string.Empty, r.TextoONulo("Nombres") ?? string.Empty,
                r.TextoONulo("Correo") ?? string.Empty, r.TextoONulo("TipoDocumento"), r.TextoONulo("NumeroDocumento"),
                r.TextoONulo("Telefono"), r.EnteroONulo("Edad"));
        });

    public Task ActualizarMisDatosAsync(DatosCliente datos, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Web, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "seg.usp_ActualizarMisDatos");
            cmd.Agregar("@Apellidos", SqlDbType.NVarChar, datos.Apellidos, 100);
            cmd.Agregar("@Nombres", SqlDbType.NVarChar, datos.Nombres, 100);
            cmd.Agregar("@Correo", SqlDbType.NVarChar, datos.Correo, 120);
            cmd.Agregar("@TipoDocumento", SqlDbType.VarChar, datos.TipoDocumento, 10);
            cmd.Agregar("@NumeroDocumento", SqlDbType.VarChar, datos.NumeroDocumento, 12);
            cmd.Agregar("@Telefono", SqlDbType.VarChar, datos.Telefono, 16);
            cmd.Agregar("@Edad", SqlDbType.TinyInt, datos.Edad is int e ? (byte)e : null);
            await cmd.ExecuteNonQueryAsync(ct);
        });
}
