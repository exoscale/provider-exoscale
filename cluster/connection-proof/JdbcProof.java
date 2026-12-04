import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.Properties;
import java.util.logging.Level;
import java.util.logging.Logger;

public class JdbcProof {
    static String withVerifiedTls(String uri) {
        if (uri == null || !uri.startsWith("jdbc:postgresql://") || !uri.contains("&sslmode=require&")) {
            throw new IllegalArgumentException("Expected the application JDBC URI");
        }
        String verified = uri.replace("&sslmode=require&", "&sslmode=verify-full&");
        Properties parsed = org.postgresql.Driver.parseURL(verified, new Properties());
        if (parsed == null || !"verify-full".equals(parsed.getProperty("sslmode"))) {
            throw new IllegalArgumentException("JDBC certificate verification must remain enabled");
        }
        return verified;
    }

    public static void main(String[] args) {
        // Driver diagnostics must not expose the generated credentials in the URI.
        Logger.getLogger("org.postgresql").setLevel(Level.OFF);
        try {
            String uri = withVerifiedTls(System.getenv("JDBC_URI"));
            Properties properties = new Properties();
            properties.setProperty("sslrootcert", System.getenv("JDBC_CA_FILE"));
            properties.setProperty("connectTimeout", "30");
            properties.setProperty("socketTimeout", "30");
            try (Connection connection = DriverManager.getConnection(uri, properties);
                 Statement statement = connection.createStatement();
                 ResultSet result = statement.executeQuery(
                     "SELECT current_database() AS database, current_user AS username, "
                     + "ssl AS tls, version AS tls_version FROM pg_stat_ssl WHERE pid = pg_backend_pid();")) {
                if (!result.next() || !"application".equals(result.getString(1))
                    || !"application".equals(result.getString(2)) || !result.getBoolean(3)) {
                    throw new IllegalStateException("Unexpected database, user or TLS state");
                }
                System.out.println("JDBC driver: " + connection.getMetaData().getDriverVersion());
                System.out.println("database|username|tls|tls_version");
                System.out.println(result.getString(1) + "|" + result.getString(2)
                    + "|" + result.getBoolean(3) + "|" + result.getString(4));
            }
        } catch (Exception error) {
            String detail = error instanceof SQLException
                ? ((SQLException) error).getSQLState() : error.getClass().getSimpleName();
            System.err.println("JDBC proof failed (" + detail + ")");
            System.exit(1);
        }
    }
}
