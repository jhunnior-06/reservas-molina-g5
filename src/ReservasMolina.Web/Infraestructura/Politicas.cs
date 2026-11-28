namespace ReservasMolina.Web.Infraestructura;

/// <summary>Políticas de autorización por perfil.</summary>
public static class Politicas
{
    public const string Venta = "Venta";              // Boletería y cliente web
    public const string Boleteria = "Boleteria";
    public const string Supervision = "Supervision";
    public const string Cliente = "Cliente";           // solo cliente web ("Mis datos")
}
