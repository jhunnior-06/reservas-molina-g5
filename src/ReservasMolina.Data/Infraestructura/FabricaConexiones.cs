using System.Data;
using Microsoft.Data.SqlClient;
using ReservasMolina.Core.Abstracciones;
using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;

namespace ReservasMolina.Data.Infraestructura;

/// <summary>
/// Abre conexiones con el usuario de SQL Server que corresponde al perfil y comunica a la base
/// quién es la persona que opera (SESSION_CONTEXT 'usuario', de solo lectura). Así los
/// procedimientos aplican "solo tus reservas" y la auditoría registra al usuario real.
/// Al devolver la conexión al pool, SQL Server limpia el SESSION_CONTEXT automáticamente.
/// </summary>
public sealed class FabricaConexiones
{
    private readonly OpcionesConexion _opciones;
    private readonly IUsuarioActual _usuario;

    public FabricaConexiones(OpcionesConexion opciones, IUsuarioActual usuario)
    {
        _opciones = opciones;
        _usuario = usuario;
    }

    /// <summary>Conexión del perfil del usuario autenticado.</summary>
    public Task<SqlConnection> AbrirDelPerfilAsync(CancellationToken ct) =>
        AbrirAsync(ConexionDelPerfil(), ct);

    public TipoConexion ConexionDelPerfil() => _usuario.Perfil switch
    {
        Perfil.Boleteria => TipoConexion.Boleteria,
        Perfil.Web => TipoConexion.Web,
        Perfil.Supervision => TipoConexion.Supervision,
        _ => throw new AccesoDenegadoException("Debe iniciar sesión para continuar.")
    };

    public async Task<SqlConnection> AbrirAsync(TipoConexion tipo, CancellationToken ct)
    {
        var conexion = new SqlConnection(_opciones.Obtener(tipo));
        try
        {
            await conexion.OpenAsync(ct);

            if (!string.IsNullOrEmpty(_usuario.Usuario))
            {
                await using var cmd = new SqlCommand("sys.sp_set_session_context", conexion)
                {
                    CommandType = CommandType.StoredProcedure
                };
                cmd.Parameters.Add(new SqlParameter("@key", SqlDbType.NVarChar, 128) { Value = "usuario" });
                cmd.Parameters.Add(new SqlParameter("@value", SqlDbType.NVarChar, 64) { Value = _usuario.Usuario });
                cmd.Parameters.Add(new SqlParameter("@read_only", SqlDbType.Bit) { Value = true });
                await cmd.ExecuteNonQueryAsync(ct);
            }

            return conexion;
        }
        catch
        {
            await conexion.DisposeAsync();
            throw;
        }
    }
}
