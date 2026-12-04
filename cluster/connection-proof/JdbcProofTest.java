import java.util.Properties;

public class JdbcProofTest {
    public static void main(String[] args) {
        String uri = "jdbc:postgresql://database.example:21699/application?"
            + "password=p%40ss%26word%2B+space%3D%3F%23&sslmode=require&user=application";
        String verified = JdbcProof.withVerifiedTls(uri);
        assert verified.equals(uri.replace("&sslmode=require&", "&sslmode=verify-full&"));
        Properties parsed = org.postgresql.Driver.parseURL(verified, new Properties());
        assert parsed != null;
        assert "p@ss&word+ space=?#".equals(parsed.getProperty("password"));
        assert "application".equals(parsed.getProperty("user"));
        assert "verify-full".equals(parsed.getProperty("sslmode"));
        for (String invalid : new String[] {
            null, "jdbc:mysql://database.example/application", uri + "&sslmode=disable"
        }) {
            try {
                JdbcProof.withVerifiedTls(invalid);
                throw new AssertionError("Accepted an invalid or unverified JDBC URI");
            } catch (IllegalArgumentException expected) {
                // Expected rejection before any network connection.
            }
        }
        System.out.println("JDBC URI parsing and TLS checks passed");
    }
}
