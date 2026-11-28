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

            DateOnly? nacimiento = r.IsDBNull(r.GetOrdinal("FechaNacimiento"))
                ? null
                : DateOnly.FromDateTime(r.GetDateTime(r.GetOrdinal("FechaNacimiento")));

            return new DatosCliente(
                r.Texto("Usuario"), r.Texto("NombreCompleto"), r.Texto("Correo"),
                r.TextoONulo("TipoDocumento"), r.TextoONulo("NumeroDocumento"), r.TextoONulo("Telefono"),
                nacimiento);
        });

    public Task ActualizarMisDatosAsync(DatosCliente datos, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Web, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "seg.usp_ActualizarMisDatos");
            cmd.Agregar("@NombreCompleto", SqlDbType.NVarChar, datos.NombreCompleto, 100);
            cmd.Agregar("@Correo", SqlDbType.NVarChar, datos.Correo, 120);
            cmd.Agregar("@TipoDocumento", SqlDbType.VarChar, datos.TipoDocumento, 10);
            cmd.Agregar("@NumeroDocumento", SqlDbType.VarChar, datos.NumeroDocumento, 12);
            cmd.Agregar("@Telefono", SqlDbType.VarChar, datos.Telefono, 15);
            cmd.Agregar("@FechaNacimiento", SqlDbType.Date,
                datos.FechaNacimiento?.ToDateTime(TimeOnly.MinValue));
            await cmd.ExecuteNonQueryAsync(ct);
        });
}
