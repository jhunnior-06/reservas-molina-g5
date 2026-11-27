using System.Data;
using System.Xml.Linq;
using Microsoft.AspNetCore.DataProtection.Repositories;
using Microsoft.Data.SqlClient;

namespace ReservasMolina.Web.Infraestructura;

/// <summary>
/// Guarda las claves de Data Protection en seg.ClaveProteccion. Sin esto, cada instancia del
/// contenedor generaría sus propias claves y las sesiones se perderían al cambiar de instancia.
/// </summary>
public sealed class RepositorioClavesSql : IXmlRepository
{
    private readonly string _cadenaConexion;

    public RepositorioClavesSql(string cadenaConexion) => _cadenaConexion = cadenaConexion;

    public IReadOnlyCollection<XElement> GetAllElements()
    {
        var claves = new List<XElement>();

        using var cn = new SqlConnection(_cadenaConexion);
        cn.Open();
        using var cmd = new SqlCommand("seg.usp_ListarClavesProteccion", cn) { CommandType = CommandType.StoredProcedure };
        using var r = cmd.ExecuteReader();
        while (r.Read())
            claves.Add(XElement.Parse(r.GetString(0)));

        return claves;
    }

    public void StoreElement(XElement element, string friendlyName)
    {
        using var cn = new SqlConnection(_cadenaConexion);
        cn.Open();
        using var cmd = new SqlCommand("seg.usp_GuardarClaveProteccion", cn) { CommandType = CommandType.StoredProcedure };
        cmd.Parameters.Add(new SqlParameter("@NombreAmigable", SqlDbType.NVarChar, 100)
        {
            Value = friendlyName.Length > 100 ? friendlyName[..100] : friendlyName
        });
        cmd.Parameters.Add(new SqlParameter("@Xml", SqlDbType.NVarChar, -1)
        {
            Value = element.ToString(SaveOptions.DisableFormatting)
        });
        cmd.ExecuteNonQuery();
    }
}
