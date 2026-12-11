namespace Fixture.Tests;

public class AmbienteTests
{
    [Fact]
    public void VariavelDeEnvChegaAoTeste()
    {
        Assert.Equal("ok", Environment.GetEnvironmentVariable("FIXTURE_FLAG"));
    }
}
