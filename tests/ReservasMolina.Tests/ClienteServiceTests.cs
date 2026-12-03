using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class ClienteServiceTests
{
    private static DatosCliente Base() =>
        new("cliente1", "Quispe Huamán", "Ana", "ana@correo.pe", "DNI", "45678912", "987654321", 26);

    [Fact]
    public void DatosCompletos_SonValidos() => ClienteService.Normalizar(Base());

    [Fact]
    public void SinTelefono_EsValido() =>
        Assert.Null(ClienteService.Normalizar(Base() with { Telefono = null }).Telefono);

    [Fact]
    public void Normalizar_LimpiaEspaciosYMayusculas()
    {
        var d = ClienteService.Normalizar(Base() with
        {
            Correo = " Ana@Correo.PE ", TipoDocumento = "dni", Telefono = "987 654 321", Apellidos = " Quispe  Huamán "
        });

        Assert.Equal("ana@correo.pe", d.Correo);
        Assert.Equal("DNI", d.TipoDocumento);
        Assert.Equal("987654321", d.Telefono);
        Assert.Equal("Quispe Huamán", d.Apellidos);
    }

    [Theory]
    [InlineData("DNI", "1234567")]     // 7 dígitos
    [InlineData("DNI", "1234567A")]    // con letra
    [InlineData("DNI", null)]          // tipo sin número
    [InlineData(null, "45678912")]     // número sin tipo
    [InlineData("RUC", "45678912")]    // tipo no admitido
    public void DocumentoInvalido_Falla(string? tipo, string? numero) =>
        Assert.Throws<ValidacionException>(() =>
            ClienteService.Normalizar(Base() with { TipoDocumento = tipo, NumeroDocumento = numero }));

    [Theory]
    [InlineData("98765")]
    [InlineData("98765432a")]
    public void TelefonoInvalido_Falla(string telefono) =>
        Assert.Throws<ValidacionException>(() => ClienteService.Normalizar(Base() with { Telefono = telefono }));

    [Theory]
    [InlineData(null)]
    [InlineData(-1)]
    [InlineData(121)]
    public void EdadInvalida_Falla(int? edad) =>
        Assert.Throws<ValidacionException>(() => ClienteService.Normalizar(Base() with { Edad = edad }));

    [Fact]
    public void CorreoInvalido_Falla() =>
        Assert.Throws<ValidacionException>(() => ClienteService.Normalizar(Base() with { Correo = "ana-correo" }));
}
