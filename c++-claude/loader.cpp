#include "loader.hpp"

#include <algorithm>
#include <format>
#include <fstream>
#include <iterator>
#include <map>
#include <set>
#include <utility>
#include <variant>

namespace tour {
namespace {

// A minimal strict JSON reader: the C++ standard library has none.
struct Value {
    using Array = std::vector<Value>;
    using Object = std::vector<std::pair<std::string, Value>>;
    std::variant<std::nullptr_t, bool, double, std::string, Array, Object> data;
};

class Parser {
public:
    explicit Parser(std::string_view text) : text_(text) {}

    Value document() {
        Value v = value(0);
        skip_space();
        if (pos_ != text_.size()) fail("unexpected text after the document");
        return v;
    }

private:
    static constexpr int max_depth = 64;

    std::string_view text_;
    std::size_t pos_ = 0;

    [[noreturn]] void fail(std::string_view why) const {
        const auto line = 1 + std::ranges::count(text_.substr(0, pos_), '\n');
        throw LoadError(std::format("invalid JSON at line {}: {}", line, why));
    }

    void skip_space() {
        while (pos_ < text_.size() && std::string_view(" \t\r\n").contains(text_[pos_])) ++pos_;
    }

    char peek() const { return pos_ < text_.size() ? text_[pos_] : '\0'; }

    bool consume(char c) {
        skip_space();
        if (peek() != c) return false;
        ++pos_;
        return true;
    }

    void expect(char c) {
        if (!consume(c)) fail(std::format("expected '{}'", c));
    }

    Value value(int depth) {
        if (depth > max_depth) fail("nested too deeply");
        skip_space();
        switch (peek()) {
            case '{': return {object(depth)};
            case '[': return {array(depth)};
            case '"': return {string()};
            case 't': literal("true"); return {true};
            case 'f': literal("false"); return {false};
            case 'n': literal("null"); return {nullptr};
            default: return {number()};
        }
    }

    Value::Object object(int depth) {
        Value::Object out;
        std::set<std::string> keys;
        expect('{');
        if (consume('}')) return out;
        do {
            skip_space();
            std::string key = string();
            if (!keys.insert(key).second) fail(std::format("duplicate key \"{}\"", key));
            expect(':');
            Value v = value(depth + 1);
            out.emplace_back(std::move(key), std::move(v));
        } while (consume(','));
        expect('}');
        return out;
    }

    Value::Array array(int depth) {
        Value::Array out;
        expect('[');
        if (consume(']')) return out;
        do {
            out.push_back(value(depth + 1));
        } while (consume(','));
        expect(']');
        return out;
    }

    unsigned hex4() {
        unsigned code = 0;
        for (int i = 0; i < 4; ++i, ++pos_) {
            const char c = peek();
            code <<= 4;
            if (c >= '0' && c <= '9') code += c - '0';
            else if (c >= 'a' && c <= 'f') code += c - 'a' + 10;
            else if (c >= 'A' && c <= 'F') code += c - 'A' + 10;
            else fail("bad \\u escape");
        }
        return code;
    }

    void append_utf8(std::string& out, unsigned code) {
        if (code < 0x80) {
            out += static_cast<char>(code);
            return;
        }
        const int extra = code < 0x800 ? 1 : code < 0x10000 ? 2 : 3;
        out += static_cast<char>((0xF00 >> (extra + 1) & 0xFF) | (code >> (6 * extra)));
        for (int i = extra - 1; i >= 0; --i)
            out += static_cast<char>(0x80 | ((code >> (6 * i)) & 0x3F));
    }

    std::string string() {
        if (peek() != '"') fail("expected a string");
        ++pos_;
        std::string out;
        while (true) {
            if (pos_ >= text_.size()) fail("unterminated string");
            const char c = text_[pos_++];
            if (c == '"') return out;
            if (static_cast<unsigned char>(c) < 0x20) fail("control character in string");
            if (c != '\\') {
                out += c;
                continue;
            }
            if (pos_ >= text_.size()) fail("unterminated string");
            switch (text_[pos_++]) {
                case '"': out += '"'; break;
                case '\\': out += '\\'; break;
                case '/': out += '/'; break;
                case 'b': out += '\b'; break;
                case 'f': out += '\f'; break;
                case 'n': out += '\n'; break;
                case 'r': out += '\r'; break;
                case 't': out += '\t'; break;
                case 'u': {
                    unsigned code = hex4();
                    if (code >= 0xD800 && code < 0xDC00) {
                        if (!text_.substr(pos_).starts_with("\\u")) fail("unpaired surrogate");
                        pos_ += 2;
                        const unsigned low = hex4();
                        if (low < 0xDC00 || low > 0xDFFF) fail("unpaired surrogate");
                        code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
                    } else if (code >= 0xDC00 && code < 0xE000) {
                        fail("unpaired surrogate");
                    }
                    append_utf8(out, code);
                    break;
                }
                default: fail("unknown escape");
            }
        }
    }

    void literal(std::string_view word) {
        if (!text_.substr(pos_).starts_with(word)) fail("unknown value");
        pos_ += word.size();
    }

    void digits() {
        if (peek() < '0' || peek() > '9') fail("expected a value");
        while (peek() >= '0' && peek() <= '9') ++pos_;
    }

    double number() {
        const std::size_t begin = pos_;
        if (peek() == '-') ++pos_;
        if (peek() == '0') ++pos_;
        else digits();
        if (peek() == '.') {
            ++pos_;
            digits();
        }
        if (peek() == 'e' || peek() == 'E') {
            ++pos_;
            if (peek() == '+' || peek() == '-') ++pos_;
            digits();
        }
        try {
            return std::stod(std::string(text_.substr(begin, pos_ - begin)));
        } catch (const std::out_of_range&) {
            fail("number out of range");
        }
    }
};

template <class T>
const T& as(const Value& v, std::string_view what) {
    if (const T* p = std::get_if<T>(&v.data)) return *p;
    throw LoadError(std::format("{} has the wrong type", what));
}

const Value& member(const Value::Object& object, std::string_view key, std::string_view where) {
    for (const auto& [k, v] : object)
        if (k == key) return v;
    throw LoadError(std::format("{} has no \"{}\"", where, key));
}

}  // namespace

int Map::index_of(std::string_view code) const {
    for (std::size_t i = 0; i < regions.size(); ++i)
        if (regions[i].code == code) return static_cast<int>(i);
    return -1;
}

Map parse_map(std::string_view json) {
    const Value root = Parser(json).document();
    const auto& top = as<Value::Object>(root, "the document");
    const auto& states = as<Value::Object>(member(top, "states", "the document"), "\"states\"");
    if (states.empty()) throw LoadError("\"states\" is empty");

    Map map;
    std::map<std::string, int, std::less<>> index;
    for (const auto& [code, value] : states) {
        if (code.empty()) throw LoadError("a region has an empty code");
        const auto& entry = as<Value::Object>(value, "region " + code);
        index.emplace(code, static_cast<int>(map.regions.size()));
        map.regions.push_back(
            {code, as<std::string>(member(entry, "name", "region " + code), "name of " + code), {}});
    }

    std::set<std::pair<int, int>> edges;
    for (int i = 0; const auto& [code, value] : states) {
        const auto& entry = as<Value::Object>(value, "region " + code);
        for (const Value& border : as<Value::Array>(member(entry, "borders", "region " + code),
                                                    "borders of " + code)) {
            const auto& other = as<std::string>(border, "a border of " + code);
            const auto found = index.find(other);
            if (found == index.end())
                throw LoadError(std::format("{} borders unknown region \"{}\"", code, other));
            if (found->second == i) throw LoadError(code + " borders itself");
            if (!edges.emplace(i, found->second).second)
                throw LoadError(std::format("{} lists {} twice", code, other));
            map.regions[i].borders.push_back(found->second);
        }
        ++i;
    }
    for (const auto& [a, b] : edges)
        if (!edges.contains({b, a}))
            throw LoadError(std::format("{} borders {} but not the reverse", map.regions[a].code,
                                        map.regions[b].code));
    return map;
}

Map load_map(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) throw LoadError("cannot open " + path);
    const std::string text{std::istreambuf_iterator<char>(in), {}};
    if (in.bad()) throw LoadError("cannot read " + path);
    return parse_map(text);
}

Map restrict_to(const Map& map, const std::vector<std::string>& codes) {
    if (codes.empty()) throw LoadError("the list of regions is empty");
    std::vector<int> new_index(map.regions.size(), -1);
    Map out;
    for (const std::string& code : codes) {
        const int old = map.index_of(code);
        if (old < 0) throw LoadError(std::format("unknown region \"{}\"", code));
        if (new_index[old] >= 0) throw LoadError(std::format("region \"{}\" listed twice", code));
        new_index[old] = static_cast<int>(out.regions.size());
        out.regions.push_back({code, map.regions[old].name, {}});
    }
    for (const std::string& code : codes) {
        const int old = map.index_of(code);
        for (int border : map.regions[old].borders)
            if (new_index[border] >= 0)
                out.regions[new_index[old]].borders.push_back(new_index[border]);
    }
    return out;
}

}  // namespace tour
