using ReservasMolina.Core.Errores;
using ReservasMolina.Core.Modelos;
using ReservasMolina.Core.Servicios;

namespace ReservasMolina.Tests;

public class PasajeroServiceTests
{
    private static DatosPasajero Base() =>
        new(null, "Quispe Huamán", "Rosa", "DNI", "12345678", "987654321", 31);

    [Fact]
    public void Normalizar_LimpiaEspaciosYMayusculas()
    {
        var d = PasajeroService.Normalizar(Base() with
        {
            Codigo = " p-26 ", Apellidos = "  Quispe   Huamán ", NumeroDocumento = " 1234 5678 ", Telefono = "987 654-321"
        });
        Assert.Equal("P-26", d.Codigo);
        Assert.Equal("Quispe Huamán", d.Apellidos);
        Assert.Equal("12345678", d.NumeroDocumento);
        Assert.Equal("987654321", d.Telefono);
    }

    [Theory]
    [InlineData("P - 123")]
    [InlineData("p 123")]
    [InlineData("P123")]
    public void NormalizarCodigo_ConEspaciosOSinGuion_SeCorrige(string codigo) =>
        Assert.Equal("P-123", PasajeroService.NormalizarCodigo(codigo));

    [Fact]
    public void Normalizar_SinCodigo_LoDejaVacioParaQueLoGenereLaBase() =>
        Assert.Null(PasajeroService.Normalizar(Base()).Codigo);

    [Fact]
    public void Normalizar_SinTelefono_EsValido() =>
        Assert.Null(PasajeroService.Normalizar(Base() with { Telefono = " " }).Telefono);

    [Theory]
    [InlineData("DNI", "1234567")]      // 7 dígitos
    [InlineData("DNI", "1234567A")]     // con letra
    [InlineData("CE", "12345")]         // muy corto
    [InlineData("PAS", "AB-12345")]     // con guion
    [InlineData("LIB", "12345678")]     // tipo no válido
    public void Normalizar_DocumentoInvalido_Falla(string tipo, string numero) =>
        Assert.Throws<ValidacionException>(() =>
            PasajeroService.Normalizar(Base() with { TipoDocumento = tipo, NumeroDocumento = numero }));

    [Fact]
    public void Normalizar_NombreConNumeros_Falla() =>
        Assert.Throws<ValidacionException>(() => PasajeroService.Normalizar(Base() with { Nombres = "Rosa2" }));

    [Theory]
    [InlineData(-1)]
    [InlineData(121)]
    public void Normalizar_EdadFueraDeRango_Falla(int edad) =>
        Assert.Throws<ValidacionException>(() => PasajeroService.Normalizar(Base() with { Edad = edad }));

}
