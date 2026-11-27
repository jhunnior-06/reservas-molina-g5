using ReservasMolina.Core.Seguridad;

namespace ReservasMolina.Tests;

public class HashClavesTests
{
    [Fact]
    public void Verificar_ClaveCorrecta_DevuelveVerdadero()
    {
        var hash = HashClaves.Crear("Molina#2026");
        Assert.True(HashClaves.Verificar("Molina#2026", hash));
    }

    [Fact]
    public void Verificar_ClaveIncorrecta_DevuelveFalso()
    {
        var hash = HashClaves.Crear("Molina#2026");
        Assert.False(HashClaves.Verificar("molina#2026", hash));
    }

    [Fact]
    public void Crear_UsaSalAleatoria()
    {
        Assert.NotEqual(HashClaves.Crear("igual"), HashClaves.Crear("igual"));
    }

    [Theory]
    [InlineData("")]
    [InlineData("texto-sin-formato")]
    [InlineData("PBKDF2-SHA512$100$abc$def")]          // iteraciones insuficientes
    [InlineData("PBKDF2-SHA512$100000$%%%$%%%")]        // Base64 inválido
    public void Verificar_HashMalFormado_DevuelveFalso(string hash)
    {
        Assert.False(HashClaves.Verificar("cualquiera", hash));
    }

    [Fact]
    public void Verificar_HashGeneradoParaLosDatosDeDemostracion()
    {
        // Mismo formato que los hashes de database/04_datos_demo.sql (generados con PBKDF2-SHA512).
        const string hashDemo = "PBKDF2-SHA512$100000$6YJ5utG/hTGxAm2yzi1w9A==$eAn0rfkfGBZp6wVRy1OAhkINFLuj/g2MW2TgsJtRuEI=";
        Assert.True(HashClaves.Verificar("Molina#2026", hashDemo));
    }
}
