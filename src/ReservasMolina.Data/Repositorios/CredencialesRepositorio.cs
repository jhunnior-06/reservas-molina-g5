using System.Data;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Data.Infraestructura;

namespace ReservasMolina.Data.Repositorios;

/// <summary>Lee credenciales (solo el hash) con el usuario técnico app_auth.</summary>
public sealed class CredencialesRepositorio : ICredencialesRepositorio
{
    private readonly FabricaConexiones _fabrica;

    public CredencialesRepositorio(FabricaConexiones fabrica) => _fabrica = fabrica;

    public Task<Credencial?> ObtenerAsync(string usuario, CancellationToken ct) =>
        Protegido.EjecutarAsync<Credencial?>(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Autenticacion, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "seg.usp_ObtenerCredencial");
            cmd.Agregar("@Usuario", SqlDbType.NVarChar, usuario, 50);

            await using var r = await cmd.ExecuteReaderAsync(ct);
            if (!await r.ReadAsync(ct)) return null;

            return new Credencial(
                r.Texto("Usuario"), r.Texto("ClaveHash"), PerfilExtensiones.DesdeCodigo(r.Texto("Perfil")),
                Convert.ToBoolean(r["Activo"]), r.FechaUtcONula("BloqueadoHastaUtc"));
        });

    public Task RegistrarAccesoAsync(string usuario, bool exitoso, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Autenticacion, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "seg.usp_RegistrarAcceso");
            cmd.Agregar("@Usuario", SqlDbType.NVarChar, usuario, 50);
            cmd.Agregar("@Exitoso", SqlDbType.Bit, exitoso);
            await cmd.ExecuteNonQueryAsync(ct);
        });

    public Task RegistrarClienteAsync(string usuario, string apellidos, string nombres, string correo, string claveHash, CancellationToken ct) =>
        Protegido.EjecutarAsync(async () =>
        {
            await using var cn = await _fabrica.AbrirAsync(TipoConexion.Autenticacion, ct);
            await using var cmd = Ejecutor.Procedimiento(cn, "seg.usp_RegistrarCliente");
            cmd.Agregar("@Usuario", SqlDbType.NVarChar, usuario, 50);
            cmd.Agregar("@Apellidos", SqlDbType.NVarChar, apellidos, 100);
            cmd.Agregar("@Nombres", SqlDbType.NVarChar, nombres, 100);
            cmd.Agregar("@Correo", SqlDbType.NVarChar, correo, 120);
            cmd.Agregar("@ClaveHash", SqlDbType.VarChar, claveHash, 200);
            await cmd.ExecuteNonQueryAsync(ct);
        });
}
