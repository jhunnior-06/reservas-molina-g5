using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class ClienteServiceTests
{
    private static readonly DateOnly Hoy = new(2026, 11, 27);

    private static DatosCliente Base() =>
        new("cliente1", "Ana Quispe", "ana@correo.pe", "DNI", "45678912", "987654321", new DateOnly(2000, 5, 10));

    [Fact]
    public void DatosCompletos_SonValidos() => ClienteService.Validar(Base(), Hoy);

    [Fact]
    public void SoloNombreYCorreo_SonValidos() =>
        ClienteService.Validar(Base() with { TipoDocumento = null, NumeroDocumento = null, Telefono = null, FechaNacimiento = null }, Hoy);

    [Fact]
    public void Normalizar_LimpiaEspaciosYMayusculas()
    {
        var d = ClienteService.Normalizar(Base() with { Correo = " Ana@Correo.PE ", TipoDocumento = "dni", Telefono = "987 654 321", NumeroDocumento = " " });

        Assert.Equal("ana@correo.pe", d.Correo);
        Assert.Equal("DNI", d.TipoDocumento);
        Assert.Equal("987654321", d.Telefono);
        Assert.Null(d.NumeroDocumento);
    }

    [Theory]
    [InlineData("DNI", "1234567")]     // 7 dígitos
    [InlineData("DNI", "1234567A")]    // con letra
    [InlineData("DNI", null)]          // tipo sin número
    [InlineData(null, "45678912")]     // número sin tipo
    [InlineData("RUC", "45678912")]    // tipo no admitido
    public void DocumentoInvalido_Falla(string? tipo, string? numero) =>
        Assert.Throws<ValidacionException>(() =>
            ClienteService.Validar(Base() with { TipoDocumento = tipo, NumeroDocumento = numero }, Hoy));

    [Theory]
    [InlineData("98765")]
    [InlineData("98765432a")]
    public void TelefonoInvalido_Falla(string telefono) =>
        Assert.Throws<ValidacionException>(() => ClienteService.Validar(Base() with { Telefono = telefono }, Hoy));

    [Fact]
    public void NacimientoEnElFuturo_Falla() =>
        Assert.Throws<ValidacionException>(() =>
            ClienteService.Validar(Base() with { FechaNacimiento = Hoy.AddDays(1) }, Hoy));
}
