import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Reads and validates a states file. The JDK has no JSON library, so this
 * includes a small strict parser.
 */
final class Loader {

    /** Thrown when the file is not valid JSON or does not describe a valid map. */
    static final class InvalidMapException extends Exception {
        private static final long serialVersionUID = 1L;

        InvalidMapException(String message) {
            super(message);
        }
    }

    private static final int MAX_NESTING = 100;

    private final String text;
    private int at;
    private int depth;

    private Loader(String text) {
        this.text = text;
    }

    static Graph load(Path file) throws IOException, InvalidMapException {
        return parse(Files.readString(file));
    }

    static Graph parse(String json) throws InvalidMapException {
        Loader parser = new Loader(json);
        Object document = parser.value();
        parser.skipSpace();
        if (parser.at < json.length()) {
            throw parser.error("unexpected text after the document");
        }
        return toGraph(document);
    }

    private static Graph toGraph(Object document) throws InvalidMapException {
        Map<?, ?> root = asObject(document, "the document");
        Map<?, ?> states = asObject(root.get("states"), "\"states\"");

        List<String> codes = new ArrayList<>();
        for (Object code : states.keySet()) {
            codes.add((String) code);
        }
        Map<String, Integer> index = new LinkedHashMap<>();
        for (String code : codes) {
            index.put(code, index.size());
        }

        int[][] adj = new int[codes.size()][];
        List<Set<Integer>> borderSets = new ArrayList<>();
        for (int i = 0; i < codes.size(); i++) {
            String code = codes.get(i);
            Map<?, ?> state = asObject(states.get(code), "state " + code);
            if (!(state.get("name") instanceof String)) {
                throw new InvalidMapException("state " + code + ": \"name\" must be a string");
            }
            if (!(state.get("borders") instanceof List<?> borders)) {
                throw new InvalidMapException("state " + code + ": \"borders\" must be an array");
            }
            adj[i] = new int[borders.size()];
            Set<Integer> seen = new HashSet<>();
            for (int j = 0; j < adj[i].length; j++) {
                Integer neighbour = borders.get(j) instanceof String s ? index.get(s) : null;
                if (neighbour == null) {
                    throw new InvalidMapException(
                            "state " + code + " borders an unknown region: " + borders.get(j));
                }
                if (neighbour == i) {
                    throw new InvalidMapException("state " + code + " borders itself");
                }
                if (!seen.add(neighbour)) {
                    throw new InvalidMapException(
                            "state " + code + " lists a border twice: " + borders.get(j));
                }
                adj[i][j] = neighbour;
            }
            borderSets.add(seen);
        }

        for (int i = 0; i < adj.length; i++) {
            for (int neighbour : adj[i]) {
                if (!borderSets.get(neighbour).contains(i)) {
                    throw new InvalidMapException("border is not mutual: " + codes.get(i)
                            + " lists " + codes.get(neighbour) + " but not the reverse");
                }
            }
        }
        return new Graph(List.copyOf(codes), adj);
    }

    private static Map<?, ?> asObject(Object value, String what) throws InvalidMapException {
        if (value instanceof Map<?, ?> map) {
            return map;
        }
        throw new InvalidMapException(what + " must be an object");
    }

    private InvalidMapException error(String message) {
        return new InvalidMapException("invalid JSON at offset " + at + ": " + message);
    }

    private void skipSpace() {
        while (at < text.length() && " \t\r\n".indexOf(text.charAt(at)) >= 0) {
            at++;
        }
    }

    private boolean accept(char c) {
        skipSpace();
        if (at < text.length() && text.charAt(at) == c) {
            at++;
            return true;
        }
        return false;
    }

    private void expect(char c) throws InvalidMapException {
        if (!accept(c)) {
            throw error("expected '" + c + "'");
        }
    }

    private Object value() throws InvalidMapException {
        skipSpace();
        if (at >= text.length()) {
            throw error("unexpected end of file");
        }
        return switch (text.charAt(at)) {
            case '{' -> object();
            case '[' -> array();
            case '"' -> string();
            case 't' -> literal("true", Boolean.TRUE);
            case 'f' -> literal("false", Boolean.FALSE);
            case 'n' -> literal("null", null);
            default -> number();
        };
    }

    private Map<String, Object> object() throws InvalidMapException {
        enter();
        expect('{');
        Map<String, Object> result = new LinkedHashMap<>();
        if (!accept('}')) {
            do {
                skipSpace();
                String key = string();
                expect(':');
                if (result.containsKey(key)) {
                    throw error("duplicate key \"" + key + "\"");
                }
                result.put(key, value());
            } while (accept(','));
            expect('}');
        }
        depth--;
        return result;
    }

    private List<Object> array() throws InvalidMapException {
        enter();
        expect('[');
        List<Object> result = new ArrayList<>();
        if (!accept(']')) {
            do {
                result.add(value());
            } while (accept(','));
            expect(']');
        }
        depth--;
        return result;
    }

    private void enter() throws InvalidMapException {
        if (++depth > MAX_NESTING) {
            throw error("nested too deeply");
        }
    }

    private String string() throws InvalidMapException {
        if (at >= text.length() || text.charAt(at) != '"') {
            throw error("expected a string");
        }
        at++;
        StringBuilder result = new StringBuilder();
        while (at < text.length()) {
            char c = text.charAt(at++);
            if (c == '"') {
                return result.toString();
            }
            if (c < 0x20) {
                throw error("control character in string");
            }
            if (c != '\\') {
                result.append(c);
                continue;
            }
            if (at >= text.length()) {
                break;
            }
            char escape = text.charAt(at++);
            switch (escape) {
                case '"', '\\', '/' -> result.append(escape);
                case 'b' -> result.append('\b');
                case 'f' -> result.append('\f');
                case 'n' -> result.append('\n');
                case 'r' -> result.append('\r');
                case 't' -> result.append('\t');
                case 'u' -> result.append(unicode());
                default -> throw error("bad escape");
            }
        }
        throw error("unterminated string");
    }

    private char unicode() throws InvalidMapException {
        if (at + 4 > text.length()) {
            throw error("bad \\u escape");
        }
        int code = 0;
        for (int i = 0; i < 4; i++) {
            int digit = Character.digit(text.charAt(at++), 16);
            if (digit < 0) {
                throw error("bad \\u escape");
            }
            code = code * 16 + digit;
        }
        return (char) code;
    }

    private Object literal(String word, Object result) throws InvalidMapException {
        if (!text.startsWith(word, at)) {
            throw error("unexpected value");
        }
        at += word.length();
        return result;
    }

    private Double number() throws InvalidMapException {
        int start = at;
        while (at < text.length() && "+-.eE0123456789".indexOf(text.charAt(at)) >= 0) {
            at++;
        }
        String token = text.substring(start, at);
        if (!token.matches("-?(0|[1-9]\\d*)(\\.\\d+)?([eE][+-]?\\d+)?")) {
            throw error("unexpected value");
        }
        return Double.valueOf(token);
    }
}
