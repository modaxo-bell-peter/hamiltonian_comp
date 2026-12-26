const std = @import("std");

const Node = struct {
    name: [_]u8,
    neighbours: [][_]u8


fn LoadUSStates() void {

	
    AddNode("wa", 2, "or", "id");
	AddNode("or", 4, "wa", "id", "nv", "ca");
	AddNode("ca", 3, "or", "nv", "az");
	AddNode("id", 6, "wa", "or", "nv", "ut", "wy", "mt");
	AddNode("nv", 5, "or", "ca", "az", "ut", "id");
	AddNode("ut", 5, "id", "nv", "az", "co", "wy");
	AddNode("az", 4, "ca", "nv", "ut", "nm");
	AddNode("mt", 4, "id", "wy", "sd", "nd");
	AddNode("wy", 6, "mt", "id", "ut", "co", "ne", "sd");
	AddNode("co", 6, "wy", "ut", "nm", "ok", "ks", "ne");
	AddNode("nm", 4, "co", "az", "tx", "ok");
	AddNode("nd", 3, "mt", "sd", "mn");
	AddNode("sd", 6, "nd", "mt", "wy", "ne", "ia", "mn");
	AddNode("ne", 6, "sd", "wy", "co", "ks", "mo", "ia");
	AddNode("ks", 4, "ne", "co", "ok", "mo");
	AddNode("ok", 6, "ks", "co", "nm", "tx", "ar", "mo");
	AddNode("tx", 4, "ok", "nm", "la", "ar");
	AddNode("mn", 4, "nd", "sd", "ia", "wi");
	AddNode("ia", 6, "mn", "sd", "ne", "mo", "il", "wi");
	AddNode("mo", 8, "ia", "ne", "ks", "ok", "ar", "tn", "ky", "il");
	AddNode("ar", 6, "mo", "ok", "tx", "la", "ms", "tn");
	AddNode("la", 3, "ar", "tx", "ms");
	AddNode("wi", 3, "mn", "ia", "il");
	AddNode("il", 5, "wi", "ia", "mo", "ky", "in");
	AddNode("tn", 9, "ky", "mo", "ar", "ms", "al", "ga", "nc", "va", "ky");
	AddNode("ms", 5, "tn", "ar", "la", "al", "tn");
	AddNode("mi", 2, "in", "oh");
	AddNode("in", 4, "mi", "il", "ky", "oh");
	AddNode("ky", 8, "oh", "in", "il", "mo", "tn", "va", "wv", "oh");
	AddNode("al", 4, "tn", "ms", "fl", "ga");
	AddNode("ga", 5, "nc", "tn", "al", "fl", "sc");
	AddNode("oh", 5, "mi", "in", "ky", "wv", "pa");
	AddNode("wv", 5, "pa", "oh", "ky", "va", "md");
	AddNode("ny", 5, "pa", "nj", "ct", "ma", "vt");
	AddNode("nj", 3, "ny", "pa", "de");
	AddNode("pa", 6, "ny", "nj", "oh", "wv", "md", "de");
	AddNode("va", 6, "md", "wv", "ky", "tn", "nc", "wdc");
	AddNode("nc", 4, "va", "tn", "ga", "sc");
	AddNode("sc", 2, "nc", "ga");
	AddNode("fl", 2, "ga", "al");
	AddNode("me", 1, "nh");
	AddNode("nh", 3, "me", "vt", "ma");
	AddNode("vt", 3, "nh", "ny", "ma");
	AddNode("ma", 5, "nh", "vt", "ny", "ct", "ri");
	AddNode("ct", 3, "ma", "ny", "ri");
	AddNode("ri", 2, "ma", "ct");
	AddNode("de", 3, "pa", "md", "nj");
	AddNode("md", 5, "pa", "wv", "va", "de", "wdc");
	AddNode("wdc", 2, "md", "va");


	/* UNUSED - PRINT NETWORK FOR DIAGNOSTICS
	for (State* i = gStates; i != NULL; i = i->pNext)
		{
			std::cout << i->Key << "[";
			for (int j = 0; j < i->Children_Count; j++)
			{
				std::cout << i->Children[j]->Key;
				std::cout << "|";
			}
			std::cout << "]\r\n";
		}
		std::cout << "Press [Enter] to exit";
		std::cin.ignore();*/
}


const easternHalf = 

pub fn main() !void {
    // Prints to stderr (it's a shortcut based on `std.io.getStdErr()`)
    std.debug.print("All your {s} are belong to us.\n", .{"codebase"});

    // stdout is for the actual output of your application, for example if you
    // are implementing gzip, then only the compressed bytes should be sent to
    // stdout, not any debugging messages.
    const stdout_file = std.io.getStdOut().writer();
    var bw = std.io.bufferedWriter(stdout_file);
    const stdout = bw.writer();

    try stdout.print("Run `zig build test` to run the tests.\n", .{});

    try bw.flush(); // don't forget to flush!
}

test "simple test" {
    var list = std.ArrayList(i32).init(std.testing.allocator);
    defer list.deinit(); // try commenting this out and see if zig detects the memory leak!
    try list.append(42);
    try std.testing.expectEqual(@as(i32, 42), list.pop());
}
