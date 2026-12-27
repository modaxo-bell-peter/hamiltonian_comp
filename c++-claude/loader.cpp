#include "loader.hpp"

#include <algorithm>
#include <charconv>
#include <fstream>
#include <map>
#include <set>
#include <sstream>
#include <variant>

namespace {

// C++ has no JSON support in its standard library, so this is a small parser.
struct Value;
using Array = std::vector<Value>;
using Object = std::map<std::string, Value, std::less<>>;

struct Value {
    // Numbers, booleans and null are accepted but never used: monostate.
    std::variant<std::monostate, std::string, Array, Object> data;
};

class Parser {
public:
    explicit Parser(std::string_view text) : text_(text) {}

    Value document() {
        Value result = value(0);
        skip_space();
        if (pos_ != text_.size()) fail("unexpected text after the document");
        return result;
    }

private:
    static constexpr int max_depth = 64;

    [[noreturn]] void fail(const std::string& what) const {
        const auto end = text_.begin() + static_cast<std::ptrdiff_t>(std::min(pos_, text_.size()));
        const auto line = 1 + std::count(text_.begin(), end, '\n');
        throw LoadError("invalid JSON at line " + std::to_string(line) + ": " + what);
    }

    void skip_space() {
        while (pos_ < text_.size() && std::string_view(" \t\r\n").contains(text_[pos_])) ++pos_;
    }

    bool consume(char c) {
        skip_space();
        if (pos_ >= text_.size() || text_[pos_] != c) return false;
        ++pos_;
        return true;
    }

    void expect(char c) {
        if (!consume(c)) fail(std::string("expected '") + c + "'");
    }

    Value value(int depth) {
        if (depth > max_depth) fail("nested too deeply");
        skip_space();
        if (pos_ >= text_.size()) fail("unexpected end of input");
        if (text_[pos_] == '"') return {string()};
        if (consume('[')) {
            Array items;
            if (consume(']')) return {std::move(items)};
            do items.push_back(value(depth + 1));
            while (consume(','));
            expect(']');
            return {std::move(items)};
        }
        if (consume('{')) {
            Object members;
            if (consume('}')) return {std::move(members)};
            do {
                skip_space();
                std::string key = string();
                expect(':');
                if (!members.emplace(key, value(depth + 1)).second) fail("duplicate key \"" + key + "\"");
            } while (consume(','));
            expect('}');
            return {std::move(members)};
        }
        scalar();
        return {};
    }

    void scalar() {
        for (std::string_view word : {"true", "false", "null"}) {
            if (text_.substr(pos_).starts_with(word)) {
                pos_ += word.size();
                return;
            }
        }
        double number = 0;
        const char* begin = text_.data() + pos_;
        const auto [end, error] = std::from_chars(begin, text_.data() + text_.size(), number);
        if (error != std::errc{}) fail("unexpected character");
        pos_ += static_cast<std::size_t>(end - begin);
    }

    char next() {
        if (pos_ >= text_.size()) fail("unterminated string");
        return text_[pos_++];
    }

    unsigned hex4() {
        unsigned code = 0;
        for (int i = 0; i < 4; ++i) {
            const char c = next();
            unsigned digit = 0;
            if (std::from_chars(&c, &c + 1, digit, 16).ec != std::errc{}) fail("bad \\u escape");
            code = code * 16 + digit;
        }
        return code;
    }

    static void append_utf8(std::string& out, unsigned code) {
        if (code < 0x80) {
            out += static_cast<char>(code);
            return;
        }
        const int extra = code < 0x800 ? 1 : code < 0x10000 ? 2 : 3;
        out += static_cast<char>((0xF00 >> (extra + 1)) | (code >> (6 * extra)));
        for (int i = extra - 1; i >= 0; --i) out += static_cast<char>(0x80 | ((code >> (6 * i)) & 0x3F));
    }

    std::string string() {
        if (next() != '"') fail("expected a string");
        std::string out;
        for (char c = next(); c != '"'; c = next()) {
            if (static_cast<unsigned char>(c) < 0x20) fail("control character in string");
            if (c != '\\') {
                out += c;
                continue;
            }
            switch (const char escape = next()) {
                case '"': case '\\': case '/': out += escape; break;
                case 'b': out += '\b'; break;
                case 'f': out += '\f'; break;
                case 'n': out += '\n'; break;
                case 'r': out += '\r'; break;
                case 't': out += '\t'; break;
                case 'u': {
                    unsigned code = hex4();
                    if (code >= 0xD800 && code < 0xDC00) {
                        if (next() != '\\' || next() != 'u') fail("unpaired surrogate");
                        const unsigned low = hex4();
                        if (low < 0xDC00 || low > 0xDFFF) fail("unpaired surrogate");
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
                    }
                    append_utf8(out, code);
                    break;
                }
                default: fail("unknown escape");
            }
        }
        return out;
    }

    std::string_view text_;
    std::size_t pos_ = 0;
};

template <class T>
const T& as(const Value& value, std::string_view what) {
    if (const T* result = std::get_if<T>(&value.data)) return *result;
    throw LoadError(std::string(what) + " has the wrong type");
}

template <class T>
const T& member(const Object& object, std::string_view key, std::string_view where) {
    const auto found = object.find(key);
    if (found == object.end()) throw LoadError(std::string(where) + " has no \"" + std::string(key) + "\"");
    return as<T>(found->second, "\"" + std::string(key) + "\" in " + std::string(where));
}

}  // namespace

Graph parse_graph(std::string_view json) {
    const Value document = Parser(json).document();
    const auto& states = member<Object>(as<Object>(document, "the document"), "states", "the document");

    Graph graph;
    std::map<std::string, int> index;
    for (const auto& [code, unused] : states) {
        if (code.empty()) throw LoadError("empty region code");
        index.emplace(code, graph.size());
        graph.codes.push_back(code);
    }

    for (const auto& [code, entry] : states) {
        const std::string where = "region \"" + code + "\"";
        const auto& region = as<Object>(entry, where);
        member<std::string>(region, "name", where);

        std::set<int> borders;
        for (const Value& item : member<Array>(region, "borders", where)) {
            const auto& other = as<std::string>(item, "a border of " + where);
            const auto found = index.find(other);
            if (found == index.end()) throw LoadError(where + " borders unknown region \"" + other + "\"");
            if (other == code) throw LoadError(where + " borders itself");
            if (!borders.insert(found->second).second) throw LoadError(where + " lists \"" + other + "\" twice");
        }
        graph.adjacent.emplace_back(borders.begin(), borders.end());
    }

    for (int a = 0; a < graph.size(); ++a) {
        for (int b : graph.adjacent[a]) {
            if (!std::ranges::binary_search(graph.adjacent[b], a)) {
                throw LoadError("border is not mutual: \"" + graph.codes[a] + "\" lists \"" + graph.codes[b] + "\"");
            }
        }
    }
    return graph;
}

Graph load_graph(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary);
    std::ostringstream contents;
    if (!file || !(contents << file.rdbuf())) throw LoadError("cannot read " + path.string());
    return parse_graph(contents.str());
}

Graph subgraph(const Graph& graph, const std::vector<std::string>& codes) {
    std::vector<int> renumbered(graph.codes.size(), -1);
    Graph result;
    for (const std::string& code : codes) {
        const int old = graph.find(code);
        if (old < 0) throw LoadError("unknown region \"" + code + "\"");
        if (renumbered[old] >= 0) throw LoadError("region \"" + code + "\" is repeated");
        renumbered[old] = result.size();
        result.codes.push_back(code);
    }
    for (const std::string& code : codes) {
        auto& borders = result.adjacent.emplace_back();
        for (int other : graph.adjacent[graph.find(code)]) {
            if (renumbered[other] >= 0) borders.push_back(renumbered[other]);
        }
        std::ranges::sort(borders);
    }
    return result;
}
