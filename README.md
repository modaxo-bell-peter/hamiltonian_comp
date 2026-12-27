# hamiltonian_comp: Performance versus Clarity

## Introduction

Much of what Modaxo does is around solving various versions of the travelling
salesman problem in the context of demand-responsive public transport.
Finding a [Hamiltonian path](https://en.wikipedia.org/wiki/Hamiltonian_path)
is a related but simpler problem.  The aim is to find a path in an undirected
graph that visits all nodes exactly once.

I set implementing the Hamiltonian problem in Ruby as a fun exercise for a dev
workshop. A couple of years later, I then implemented the same basic algorithm
across many different languages. Colleagues added further languages.

Each implementation allowed us to explore the strengths and weaknesses of the
language both in terms of expressive power, but also execution speed.

I have tried to structure the different implementations in roughly the same way.
That is the actual algorithm is in its own file.

## Clarity

I was particularly interested in comparing expressiveness of code against
execution speed.  Measuring expressiveness is really difficult as it includes
personal preferences.  I therefore chose lines of code. 
This is an indirect and not great measure of that. 
The figure is the number of lines of code counted by [tokei](https://github.com/XAMPPRocky/tokei)
(version 15.0), added up over the source files required to build and execute the
code.  Blank lines and comment lines are not counted; a line that holds both code and a
trailing comment is counted as code.  It is a count of lines of code, not of statements:
a line holding only a closing brace counts.  Build files such as `pom.xml` are not
counted, and the Elixir `.exc` file was counted as Elixir.

## Execution

This round of measurements was taken in December 2026 on a Dell XPS 13 (9350)
with an Intel Core Ultra 7 256V (8 cores) and 16 GB of memory, running
Ubuntu 26.04 LTS on mains power.  Only a terminal was running, apart from an
idle JetBrains Toolbox.  The original measurements (May 2020, Dell XPS 13 9360,
8th generation i7, Ubuntu 20.04) are not comparable with these: the hardware and
every language version has changed.

These are the versions used, with the date each was released:

| Language                  | Version | Released   |
|---------------------------|---------|------------|
| C++ (g++)                 | 15.2.0  | 2025-08-08 |
| C# (.NET)                 | 10.0.16 | 2026-12-08 |
| Crystal                   | 1.22.3  | 2026-11-13 |
| Dart                      | 3.14.5  | 2026-12-22 |
| Elixir                    | 1.20.5  | 2026-10-29 |
| Erlang/OTP (runs Elixir)  | 29.2.1  | 2026-12-21 |
| Go                        | 1.26.1  | 2026-03-06 |
| Haskell (GHC)             | 9.12.5  | 2026-12-08 |
| Java (OpenJDK)            | 26.0.2  | 2026-07-21 |
| Node.js (runs Typescript) | 23.11.0 | 2025-04-01 |
| Python                    | 3.14.4  | 2026-04-07 |
| Ruby                      | 4.1.0   | 2026-12-25 |
| Rust                      | 1.101.0 | 2026-12-24 |
| Scala                     | 3.10.1  | 2026-11-11 |
| Typescript (tsc)          | 7.1.2   | 2026-12-17 |

Every implementation searches for a path starting from `wdc`.  None of the
implementations explicitly parallelises the algorithm: each is a single sequential
depth-first search, and I did not restrict the runs to a single core.  Some
languages can still make use of several cores on their own, for example by running
garbage collection or background compilation on other threads (the JVM, .NET,
Node.js and Go), so a result is not guaranteed to come from a single core.  For most
languages the code was executed 5 times and the figure reported is the
mean.  For the programs that run a warm-up phase (Java, C#, Dart and Scala) the
search is repeated many times and the figure is the steady-state mean after
warm-up: for Java (Spring) and C# the mean of the last 5 of 30 runs; for pure Java
the program's own average of 10 runs after 30 warm-up runs; for Scala the mean of 5
runs after 30 warm-up runs; for Dart (run with `dart run`) the mean of the last
20 of 30 runs.  Ruby runs the search 20 times and the figure is the
mean of all 20.  The first run in a process is usually a little slower than
the rest while the CPU speeds up.

Truffle Ruby, which was included in the 2020 results, has not been re-measured.

## The Problem and its solution

As already stated, we have an un-directed graph of nodes connected by arcs.  The Hamiltonian path is the path that visits each node exactly once.  

Finding the Hamiltonian path is an NP-complete problem.  In other words, until we have checked every combination, we do not know for sure that the Hamiltonian curve exists.  Our approach is to implement a depth-first recursive search algorithm.

## The Results

And here are the results:

![Scatter Graph of language performance](./scatter_plot_comp.png)

The chart plots execution time (log scale) against lines of code as counted by
tokei, for the December 2026 run.  The same data as a table, fastest first:

| Language        | Speed (ms) | Lines of code |
|-----------------|-----------:|--------------:|
| C++             |        2.5 |           217 |
| Dart            |        9.1 |           114 |
| C#              |       12.6 |           130 |
| Crystal         |       13.1 |           101 |
| Scala           |       13.4 |            90 |
| Typescript      |       13.6 |           115 |
| Java (pure)     |         28 |           123 |
| Rust            |       32.5 |           122 |
| Go              |       32.6 |           113 |
| Elixir          |       37.8 |            96 |
| Haskell         |         38 |            96 |
| Java (Spring)   |       43.2 |           125 |
| Ruby            |       62.0 |            95 |
| Python          |       74.9 |            84 |

Two of these figures are coarser than the rest: Haskell's `timeit` reports CPU
time in steps of 10ms, and C++ is the mean of three invocations of five runs each
(individual runs ranged from 1.1 to 4.4ms).

What surprises me is that the difference in measured lines of code is not more
significant between Python, Typescript, Ruby, Crystal, Elixir and Go.  My guess is that
the single line of code in Ruby is more expressive than Go, but ultimately, both need
a single line of code to achieve the same result.  See below for more details.

Overall execution speed now falls into four clusters:

- C++ way out ahead at around 2.5ms
- A fast group between 9 and 14ms: Dart, C#, Crystal, Scala and Typescript
- A middle group between 28 and 43ms: pure Java, Rust, Go, Elixir, Haskell and Java (Spring)
- Ruby and Python right at the back, at 62 and 75ms

The Rust implementation is slower than I expected.  Its search allocates a new
`String` at every step, checks whether a state has been visited by scanning a list,
and looks nodes up in a hash map keyed by string.  I have made no attempt to tune
it; it should not be read as a statement about the language.

## The Algorithm

There is nothing sophisticated about the algorithm: it is a recursive, depth-first, exhaustive search with backtracking.
No parallel processing.

## Ruby - the original implementation
Ruby is my personal goto language when I want to explore a concept and implement something quickly.  It combines a well thought through (although admittedly slightly quirky) syntax with a very powerful object library.  As a result you can write in a single line what in other languages such as Java would
probably be many lines of code.

Ruby is interpreted.  Part of Ruby's power comes from the fact that it is a strongly typed, but dynamically type checked language.  The downside to this
approach is that the language is slow.  In this benchmark its about five times slower
than Crystal, and about twice as slow as pure Java.  Also, to make the language
thread-safe, the Ruby standard interpreter has the global interpreter lock
which ensures only one thread executes at a time, even when running on a
multi-core machine.

The implementation can be found in the [ruby](ruby/hamiltonian.rb) directory.
When I originally constructed the problem I actually created a neighbour's graph
for the whole mainland USA (excluding Alaska and Hawaii).  However, it took too
long to run, so I wrote some code to reduce the graph to the Eastern half.
I have left it in, as it helps explore a language and its ability to manipulate
hash maps and lists.

```console
# cd ruby
# ruby hamiltonian.rb
[:wdc, :md, :wv, :ky, :tn, :va, :nc, :sc, :ga, :fl, :al, :ms, :la, :ar, :mo, :ia, :mn, :wi, :il, :in, :mi, :oh, :pa, :de, :nj, :ny, :ct, :ri, :ma, :vt, :nh, :me]
[:wdc, :md, :wv, :ky, :tn, :va, :nc, :sc, :ga, :fl, :al, :ms, :la, :ar, :mo, :ia, :mn, :wi, :il, :in, :mi, :oh, :pa, :de, :nj, :ny, :ct, :ri, :ma, :vt, :nh, :me]
...
                      user     system      total        real
find hamiltonian  0.061775   0.000264   0.062039 (  0.062048)
find hamiltonian  0.061717   0.000055   0.061772 (  0.061930)
find hamiltonian  0.061430   0.000106   0.061536 (  0.061538)
...
```

Strengths or Ruby:
- Expressive language
- Pure OO - everything is an object
- Mature
- Good debuggers available

Weaknesses:
- Slow
- Poor support for parallel execution

## Crystal
[Crystal](https://crystal-lang.org/) is a new language inspired by Ruby.  It aims to provide a syntax that is similar to Ruby without being absolutely compatible.

The main difference to Ruby is that the language is compiled.  It is also statically typed.  An interesting aspect of the language is that the compiler will reason about what type a variable can be.  This means that in many instances the compiler is able to guess the permissible types for a variable without the programmer needing to spell this out.

The language has inbuilt support for concurrency using the [Communicating Sequential Processes](https://en.wikipedia.org/wiki/Communicating_sequential_processes) model.  There is no global interpreter lock as in Ruby.  Since the introduction of execution contexts, a Crystal program starts with its default context limited to one thread, so fibers run concurrently but not in parallel.  Parallelism is opt-in: you either resize the default context (`Fiber::ExecutionContext.default.resize(4)`) or start a `Fiber::ExecutionContext::Parallel` context.
The Hamiltonian search here is a single-threaded algorithm, so the timings below do not use this.

Because it is a recent language, there is less tool support.  In particular, there is currently limited debugging available.

```console
# cd crystal
# crystal build hamiltonian.cr --release
# ./hamiltonian
                       user     system      total        real
find hamiltonian complete journey = wdc -> md -> wv -> ky -> tn -> va -> nc -> sc -> ga -> fl -> al -> ms -> la -> ar -> mo -> ia -> mn -> wi -> il -> in -> mi -> oh -> pa -> de -> nj -> ny -> ct -> ri -> ma -> vt -> nh -> me
  0.019697   0.000449   0.020146 (  0.020125)
find hamiltonian complete journey = wdc -> md -> wv -> ky -> tn -> va -> nc -> sc -> ga -> fl -> al -> ms -> la -> ar -> mo -> ia -> mn -> wi -> il -> in -> mi -> oh -> pa -> de -> nj -> ny -> ct -> ri -> ma -> vt -> nh -> me
```
This puts Crystal among the fastest languages in the evaluation: level with C#,
Scala and Typescript, and behind only C++.

Strengths of Crystal:
- Expressive language based on Ruby
- Pure OO - everything is an object
- Fast

Weaknesses:
- Small community so less support
- Tool chain still in development
- Parallel execution is opt-in: the default context runs fibers on a single thread until you resize it or start a parallel one

## Elixir
[Elixir](https://elixir-lang.org/) is a functional programming language based on Erlang.  Its syntax is rubyesque.  Key features of functional programming
languages are:

* everything is immutable; once a value has been assigned to a variable it cannot change
* instead of methods, we have functions; these take a set of inputs and return an output  
* instead of if-then-else statements, functional languages rely on pattern matching
* instead of loops, functional languages rely on recursion to achieve the same

People are excited about functional languages for two reasons: firstly, it is easier to reason about whether a program is correct (at least according
to the functional programming disciples), and secondly, because of their structure
it is easier to produce concurrent programs.  This should be a significant advantage
in today's multi-core environment.

While I get all these advantages, as an OO programmer, I find the mental jump
to writing functional programs a big step.  It does not come naturally for me.

The following shows how to pre-compile and then run the code.  
```console
# elixirc hamiltonian.exc

# elixir -e Hamiltonian.run
Solution: [:wdc, :md, :wv, :ky, :tn, :va, :nc, :sc, :ga, :fl, :al, :ms, :la, :ar, :mo, :ia, :mn, :wi, :il, :in, :mi, :oh, :pa, :de, :nj, :ny, :ct, :ri, :ma, :vt, :nh, :me]
{42044, true}
Solution: [:wdc, :md, :wv, :ky, :tn, :va, :nc, :sc, :ga, :fl, :al, :ms, :la, :ar, :mo, :ia, :mn, :wi, :il, :in, :mi, :oh, :pa, :de, :nj, :ny, :ct, :ri, :ma, :vt, :nh, :me]
{37450, true}
```

The number is time for the Hamiltonian search in microseconds.  Now that I have
switched to just measuring the actual Hamiltonian search its much faster than I
expected, although it is about three times slower than Crystal.

Strengths or Elixir:
- Elixir/Erlang has a strong runtime environment making deploying large multi-core
  applications easy; this is why the Whatsapp backend is written in Erlang
- Very robust

Weaknesses:
- Functional programming takes getting used to

## Java
Thanks to Neil for implementing this.

Java remains a popular language today for enterprise applications.
As such it felt important to include it in our evaluation since it is a very
useful reference point.

Compared to Ruby, Java's syntax is not as expressive leading to more lines of
code.  While
it is fairly OO it does also have primitive types which does sometimes lead to
more complex code.

Originally, Neil implemented the version found in the Java directory.  This uses
Spring for the implementation.  Compared to the other languages, the Spring version
was slower than Typescript and Go.  Here is the build and execution of the Spring version:

```console
# cd java
# mvn clean package

... lots of output from the build processes

# java -jar target/hamiltonian-path-1.0.0-SNAPSHOT.jar
Java Hamiltonian Path
Found Path
[wdc, md, wv, ky, tn, va, nc, sc, ga, fl, al, ms, la, ar, mo, ia, mn, wi, il, in, mi, oh, pa, de, nj, ny, ct, ri, ma, vt, nh, me]
Run 1 : Duration: 71ms
Found Path
[wdc, md, wv, ky, tn, va, nc, sc, ga, fl, al, ms, la, ar, mo, ia, mn, wi, il, in, mi, oh, pa, de, nj, ny, ct, ri, ma, vt, nh, me]
Run 2 : Duration: 51ms
...
Found Path
[wdc, md, wv, ky, tn, va, nc, sc, ga, fl, al, ms, la, ar, mo, ia, mn, wi, il, in, mi, oh, pa, de, nj, ny, ct, ri, ma, vt, nh, me]
Run 30 : Duration: 43ms
```

When I told Neil that his Java version ran slower than Typescript, he was
suitably shocked, and then went an implemented a version that is pure Java
without the need for Spring.  Here is the sequence to compile and execute
the pure Java version:

```console
# cd 'java(pure)'/src
# javac Hamiltonian.java
# java Hamiltonian
wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me->
wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me->
...
average: 28ms
```

Two interesting observations arise: firstly, while Spring obviously brings
advantages, for this problem it just slows down performance;
secondly, because of the way the JIT compiler works the code gets faster as we repeat it.

Pros:
- maturity
- speed
- availability of 3rd party libraries
- great tool libraries including debuggers
- good concurrency support

Negatives:
- C++-derived syntax can be a bit cumbersome
- not pure OO
- quite restrictive static typing scheme

## Go

If I am honest, I don't know what to think about Go.  Go is really C with some
useful extra language elements added: slices (a form of dynamic arrays), maps
(same as hashes in Ruby), and direct support for concurrency through
Communicating Sequential Processes.  That is all good.

Bad, IMHO, is that unlike most other modern languages that have replaced pointers
with references to objects, Go still has explicit pointers as in C (although,
unlike C, it does not allow pointer arithmetic).  Go is also not OO, although I see this as less of a
drawback. Go's inbuilt types are not as powerful as the inbuilt types in Elixir
or Ruby.  As a programmer you have to do much more of the lifting yourself.
This almost certainly leads to more efficient programs (in terms of execution
speed), but it also leads to more code.  In my Hamiltonian problem I want to remove all neighbours
not in the eastern half of the USA.  Here is my Ruby to achieve this:

```ruby
  neighbours.delete_if { |neighbour| !states.include?(neighbour) }
```

Here is the equivalent Go:

```go
func removeUnwantedNeighbours(neighbours []string) []string {
    var new_neighbours []string

    for _, neighbour := range neighbours {
        if isWantedState(neighbour) {
            new_neighbours = append(new_neighbours, neighbour)
        }
    }

    return new_neighbours
}
```

I suspect, if I went for an implementation similar to the C++ below, the speed would dramatically
improve.  Removing and adding values from hash maps probably does not play to Go's strengths.
That said, performance is still disappointing.

Here is the command to build and run it:

```console
# cd go
# go build hamiltonian.go
# ./hamiltonian
[wdc md wv ky tn va nc sc ga fl al ms la ar mo ia mn wi il in mi oh pa de nj ny ct ri ma vt nh me]
Time to search for hamiltonian 47.405693ms
[wdc md wv ky tn va nc sc ga fl al ms la ar mo ia mn wi il in mi oh pa de nj ny ct ri ma vt nh me]
Time to search for hamiltonian 31.119449ms
```

So Go is similarly fast to Java but doesn't need the initial iteration to get
itself optimised.

Pros:
- Backed by Google
- Speed

Negatives:
- It's quite low level - means more code required to achieve an outcome
- Pointers rather than object references :-(
- not OO

## C++

C++ was the first language that tried to bridge the gap between the performance
of C and the abstractions that OO languages like Smalltalk showed.  It's not a
very expressive language.  Most things the developer will need to do by hand
(particularly garbage collection), but object libraries such as MFC have removed
some of the hard work.  My personal view is that C++ is also very complicated
and its easy to create a mess.  Concepts such as operator overloading and multiple
inheritance look great on paper but cause many issues in reality.  

This solution beats all the other solutions hands down.  However, it's not an
entirely fair comparison:

- The C++ implementation relies on the size of the problem being well defined.
  Therefore, there are no dynamic heap allocations.  Instead, everything is
  done using fixed arrays.
- It makes heavy use of a couple of global variables to keep track of things.
  Again, most OO programmers would frown upon this, but it does get the job
  done very efficiently.

To compile on linux:

```console
# g++ -O -o Hamiltonian Hamiltonian.cpp
```

And running it:

```console
# ./Hamiltonian
Found Path: wdc,md,wv,ky,tn,va,nc,sc,ga,fl,al,ms,la,ar,mo,ia,mn,wi,il,in,mi,oh,pa,de,nj,ny,ct,ri,ma,vt,nh,me,(3.713ms)
Found Path: wdc,md,wv,ky,tn,va,nc,sc,ga,fl,al,ms,la,ar,mo,ia,mn,wi,il,in,mi,oh,pa,de,nj,ny,ct,ri,ma,vt,nh,me,(3.065ms)
Found Path: wdc,md,wv,ky,tn,va,nc,sc,ga,fl,al,ms,la,ar,mo,ia,mn,wi,il,in,mi,oh,pa,de,nj,ny,ct,ri,ma,vt,nh,me,(2.699ms)
```

So, roughly 10 times faster than Java, and about 25 times faster than Ruby.
However, as stated above, this is not an entirely fair comparison since the
code has been written not to use heap objects.

Pros:
- Fast
- Well used.  Therefore lots of libraries.

Contras:
- Syntax is not as expressive as modern languages
- Overly complex concepts such as multiple inheritance and operator overloading
- User needs to do more of the heap management themselves using destructors

## Typescript

I thought it would be interesting to see
how it did with the Hamiltonian problem running on Node.js.

Typescript itself is fairly easy to work with.  It can be as strongly or weakly
typed as you like.  The object library is now fairly comprehensive, although still
not as rounded as Ruby.  I am surprised that Typescript does not have Map support
baked into the syntax like most of the other languages.  Overall, its expressiveness is
lower than Ruby but better than Go, Java or C++.

The really big surprise, though, is the execution speed.  It is faster than both
Java versions and Go, and level with Crystal.  However, it is
not anywhere near C++.  My main conclusion is that the Map functionality
has been implemented behind the scenes in very efficient C.

To transpile to Javascript on Linux:

```console
# tsc --target es2020 --sourceMap true hamiltonian.ts
```

And running it:

```console
# node hamiltonian.js
wdc-> md-> wv-> ky-> tn-> va-> nc-> sc-> ga-> fl-> al-> ms-> la-> ar-> mo-> ia-> mn-> wi-> il-> in-> mi-> oh-> pa-> de-> nj-> ny-> ct-> ri-> ma-> vt-> nh-> me
hamiltonian: 15.859ms
wdc-> md-> wv-> ky-> tn-> va-> nc-> sc-> ga-> fl-> al-> ms-> la-> ar-> mo-> ia-> mn-> wi-> il-> in-> mi-> oh-> pa-> de-> nj-> ny-> ct-> ri-> ma-> vt-> nh-> me
hamiltonian: 14.61ms
```

Pros:
- Pretty fast
- Overall, reasonable syntax with ability to be strict with types
- Good debugger

Contras:
- Inherits some of Javascripts quirks (e.g. 0 == '0' is true)

## Python

Python is the slowest language in the comparison, but also the most expressive based on lines of code.

Python's great strength are the number of libraries that exist for it.  It is the goto language for
data analytics, machine learning and AI. It is also fairly close to a pure OO-language.  It does
have a few quirks in that regard: why is the size of a list not a method on the list, but
instead a built-in function, `len()`?

```console
# python3 hamiltonian.py
wdc -> md -> wv -> ky -> tn -> va -> nc -> sc -> ga -> fl -> al -> ms -> la -> ar -> mo -> ia -> mn -> wi -> il -> in -> mi -> oh -> pa -> de -> nj -> ny -> ct -> ri -> ma -> vt -> nh -> me
Duration: 0.08191394805908203
wdc -> md -> wv -> ky -> tn -> va -> nc -> sc -> ga -> fl -> al -> ms -> la -> ar -> mo -> ia -> mn -> wi -> il -> in -> mi -> oh -> pa -> de -> nj -> ny -> ct -> ri -> ma -> vt -> nh -> me
Duration: 0.07314062118530273
```

Pros:
- one of the most popular languages with strong tool support as a result
- the goto language for data analytics, machine learning and AI

Contras:
- slow

## C#

C# is another enterprise language, Microsoft's response to Java after they fell out with Sun.  There are
three variants in the [c#](c%23/hamiltonian) directory: the plain version
(`Hamiltonian.cs`), a LINQ version and a set-based version.  The project now targets .NET 10.

```console
# cd 'c#/hamiltonian'
# dotnet run -c Release
wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me
Execution time:  00:00:00.0502523
wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me
Execution time:  00:00:00.0365250
...
wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me
Execution time:  00:00:00.0124990
```

Like Java, the .NET JIT gets faster as the search is repeated, so the reported figure is the
mean of the last 5 of 30 runs.



## Rust

The Rust version is in [rust/hamiltonian](rust/hamiltonian).  It uses string-keyed maps rather
than fixed arrays, so it is a direct counterpart of the Ruby and Go versions rather than
of the C++ one.

```console
# cd rust/hamiltonian
# cargo run --release
found path: Some(["wdc", "md", "wv", "ky", "tn", "va", "nc", "sc", "ga", "fl", "al", "ms", "la", "ar", "mo", "ia", "mn", "wi", "il", "in", "mi", "oh", "pa", "de", "nj", "ny", "ct", "ri", "ma", "vt", "nh", "me"])
43309us
```
The program runs a single search per invocation, so the figure is the mean of 5 invocations.

Rust is one of the current *in* languages. People like the fact that it is very robust:
the compiler guarantees memory safety and the absence of data races, so a whole class of bugs
cannot get past it - although a program that compiles can still be logically wrong or fail to
address the user's requirements. Because so much is checked at compile time, the generated code
needs few runtime checks (array bounds are still checked) and it compiles directly to machine
code.

Given all this, I was surprised that Rust was not faster. The code allocates a new `String` at each
step of the search, checks for visited states by scanning a list, and looks nodes up in a hash map
keyed by string. I suspect an implementation like the C++ one, using fixed arrays and no heap
allocation, would be much faster, but I have not tried it.

When hand-coding, I find the borrow mechanism difficult to get my head around, so that
my coding speed is quite slow. Others have made similar comments.

Pros:
- the compiler guarantees memory safety and freedom from data races
- supposed to be fast

Contras:
- borrow mechanism difficult to understand. Time won in debugging bad code, is probably at least in
  parts absorbed trying to understand compile-time errors

## Dart

Dart is Google's language, best known as the language of Flutter.  It is statically typed with
a C-style syntax, garbage collected, and has sound null safety.  The implementation, which was
contributed in a pull request, is in [dart](dart) as a single file, `hamiltonian.dart`.  It uses
the same structure as the others: a `HashSet` for visited states, a `Queue` for the journey,
and a recursive search with backtracking.  It declares the graph with untyped `var`, so
those maps are dynamically typed and the compiler cannot check them.  It builds and runs on
Dart 3.14 without changes.

```console
# cd dart
# dart run hamiltonian.dart
Starting at:wdc
Duration: 0:00:00.026367     wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me
Duration: 0:00:00.013032     wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me
...
Duration: 0:00:00.009585     wdc->md->wv->ky->tn->va->nc->sc->ga->fl->al->ms->la->ar->mo->ia->mn->wi->il->in->mi->oh->pa->de->nj->ny->ct->ri->ma->vt->nh->me
```

`dart run` uses the JIT compiler, which, like Java and .NET, gets faster as the search is repeated, so
the reported figure is the mean of the last 20 of 30 runs.  Compiling ahead of time with
`dart compile exe` gives a standalone binary, but its steady-state speed was slower in my
measurements, at about 12.1ms.

Dart is surprisingly fast, beating all other languages except C++ once it got to steady state. As this
was a PR and I didn't learn Dart or code the example, difficult for me to judge the expressiveness of
the language. The code does look clean and well structured. As the language is backed by Google, this
does give it some strength. However, as it's not much faster than Typescript I would probably choose
Typescript in preference given its much wider adoption.

Pros:
- Pretty fast
- Overall, reasonable syntax with ability to be strict with types
- Good toolchain

Contras:
- Google's commitment is heavily dependent on their continued support for Flutter

## Haskell


The Haskell version is in [haskell](haskell).  It needs the `timeit` package.  The path
is reported in reverse order (from `me` back to `wdc`).

Haskell is a purely functional language: values are immutable, there are no loops (recursion and list operations do that work), and side effects are kept out of ordinary functions by the type system. It is also lazy, meaning a value is only computed when something needs it. It is statically typed, with the compiler inferring most types, so the code carries few type annotations. It is compiled to native code by GHC.

It is the second functional language in the comparison after Elixir, but quite different. Elixir is dynamically typed and built for concurrency. Haskell leans on its type system. Maybe takes the place of null, so "no path found" is a value the compiler makes you handle.

The implementation is the shortest of the compiled languages after Scala (96 lines). Laziness gives the search a neat property: the recursive step builds the list of candidate paths with a list comprehension and picks the first success with find isJust, so the remaining candidates are never explored.

At 38ms it sits in the middle group, level with Elixir and Go. The figure is coarser than the others: timeit reports CPU time in 10ms steps.

```console
# cabal install --lib timeit --package-env .
# ghc -O2 -package-env .ghc.environment.x86_64-linux-9.12.5 -package containers hamiltonian.hs
# ./hamiltonian
Just ["me","nh","vt","ma","ri","ct","ny","nj","de","pa","oh","mi","in","il","wi","mn","ia","mo","ar","la","ms","al","fl","ga","sc","nc","va","tn","ky","wv","md","wdc"]
CPU time:   0.04s
```

Strengths
- Very compact code; 96 lines
- Strong static typing catches many mistakes at compile time; Maybe makes "not found" explicit
- Compiles to native code, with performance in the middle group
- Laziness gives the early exit with no extra code

Weaknesses
- Functional style and lazy evaluation take getting used to (as with Elixir)
- Laziness makes performance harder to predict

## Scala

The Scala version is in [scala/src](scala/src).  It performs 30 warm-up searches
and then 5 timed ones.  It finds a different, equally valid, path from the other
languages because it visits neighbours in a different order.

Scala runs on the JVM and combines object-oriented and functional programming. It is statically typed with strong type inference, so the code carries few type annotations, and it can call any Java library. This version is built with scala-cli, which compiles and runs a single file with no project setup.

The implementation mixes both styles. Nodes are objects (a case class) that hold direct references to their neighbours, rather than looking neighbours up by name in a map as most of the other versions do. The search itself is functional: it returns an Option instead of null, tracks visited states in an immutable Set, and uses a LazyList, so as soon as one neighbour leads to a complete path the rest are never explored. That is the same early exit that Haskell gets from laziness. The graph building is not purely functional. It uses var and a mutable Map.

At 90 lines it is the shortest implementation in the comparison apart from Python (84). At 13.4ms it is in the fast group with C#, Crystal and Typescript. It is a JIT language, so it gets faster as it repeats, and the program runs 30 warm-up searches first. It finds a different but equally valid path from the other languages, because it adds each neighbour to the front of the list, so the neighbours are visited in a different order.

```console
# cd scala/src
# scala-cli run Hamiltonnian.scala
starting state wdc
for state: wdc result was Some(List(me, nh, vt, ma, ri, ct, ny, pa, nj, de, md, wv, ky, oh, mi, in, il, wi, mn, ia, mo, tn, ar, la, ms, al, fl, ga, sc, nc, va, wdc)) and took: 15 millis
starting state wdc
for state: wdc result was Some(List(me, nh, vt, ma, ri, ct, ny, pa, nj, de, md, wv, ky, oh, mi, in, il, wi, mn, ia, mo, tn, ar, la, ms, al, fl, ga, sc, nc, va, wdc)) and took: 13 millis
...
starting state wdc
for state: wdc result was Some(List(me, nh, vt, ma, ri, ct, ny, pa, nj, de, md, wv, ky, oh, mi, in, il, wi, mn, ia, mo, tn, ar, la, ms, al, fl, ga, sc, nc, va, wdc)) and took: 13 millis
```

Strengths
- Very compact code, but with a type system as strong as Java's, so mistakes are caught at compile time
- Fast once the JIT has warmed up, level with C# and Crystal
- Full access to the Java ecosystem; can mix object-oriented and functional styles as suits the problem
- scala-cli makes the single-file case easy: one command to compile and run

Weaknesses
- Needs a JVM and a warm-up phase, so it is a poor fit if the first run matters
- Many ways to do the same thing (mutable and immutable collections, classes and case classes, var and val), so code style varies a lot between programmers
- scala-cli starts a background build server (Bloop) that keeps a JVM running afterwards. I had to stop it before benchmarking so it wouldn't affect the timings.

## Claude writing each version from scratch

The versions above were written by hand over several years.  As a second experiment I
gave Claude (model `claude-sonnet-5-6`, run unattended with `claude -p`) the same task in each language and
let it write the whole program, with no help from the existing implementations.  The task is in
[problem/PROBLEM.md](problem/PROBLEM.md) and the map is in [problem/states.json](problem/states.json).
Each language has its own directory, named `<language>-claude`, containing a link to those two files.  The language is
taken from the directory name.  Each session started with nothing but that directory, and had to write the
code, a JSON loader, tests and a `run.sh`, and report the median time of 10 runs of the route finder.  The sessions are
started with `tools/run_session.sh`, and `tools/collect.py` extracts the figures below from their transcripts.

This is a different problem from the one measured above: the route must visit all 48 contiguous states
plus the District of Columbia, not the 32 eastern ones, and the program reads the map from a file at run
time.  The times are therefore **not comparable** with the table at the top of this document.  The line counts can be set
side by side, but they measure different amounts of work (see below).  This is the second run of the experiment: the first
also asked for multi-threaded versions, and is described at the end of this section.

| Language   | Output tokens | Cost ($) | Claude's solution lines | Hand-written lines | Median (ms) |
|------------|--------------:|---------:|------------------------:|-------------------:|------------:|
| C++        |        18,525 |     0.37 |                     187 |                217 |        0.04 |
| C#         |        17,246 |     0.34 |                     200 |                130 |        0.14 |
| Crystal    |        19,591 |     0.40 |                     197 |                101 |        0.02 |
| Dart       |        16,355 |     0.32 |                     206 |                114 |        0.06 |
| Elixir     |        16,632 |     0.33 |                     174 |                 96 |        0.62 |
| Go         |        12,683 |     0.27 |                     204 |                113 |        0.03 |
| Haskell    |        17,301 |     0.36 |                     173 |                 96 |        0.48 |
| Java       |        19,027 |     0.35 |                     339 |                123 |        0.09 |
| Python     |        10,559 |     0.22 |                     173 |                 84 |        1.12 |
| Ruby       |        10,904 |     0.22 |                     131 |                 95 |        0.11 |
| Rust       |        16,492 |     0.33 |                     320 |                122 |        0.02 |
| Scala      |        15,251 |     0.30 |                     138 |                 90 |        0.69 |
| Typescript |        13,696 |     0.27 |                     172 |                115 |        0.24 |

![Bar chart of hand-written and Claude-written lines of code for each language](./loc_comparison.png)

The chart shows the two line-count columns side by side.  The blue part of each bar is the hand-written solution, and the orange part is how much longer Claude's is.

![Scatter plot of run time against lines of code for the Claude-written solutions](./scatter_plot_claude.png)

The second chart plots the Claude-written solutions' median time (log scale) against their lines of code.

![Bar chart of run time for the hand-written and Claude-written solutions in each language](./speed_comparison.png)

The third chart compares the run times of the hand-written and Claude-written solutions, on a log scale.  The two solve different problems (32 states against 49 regions) with different algorithms, so the gap is only indicative.

- **Output tokens** and **cost** are what the session generated and what it cost, taken from the transcript.  Cost includes
  reading the same context repeatedly, so the output tokens are the better measure of effort.  The thirteen sessions
  together produced 204,262 output tokens, cost $4.08 and took 24 minutes.
- **Claude's solution lines** are the lines of code (counted with tokei, as above) in the files that find the route and run the
  program.  They leave out the code that reads and validates the JSON, the tests and the build files.  **Hand-written lines** are
  the figures from the first results table (for Java, the pure Java version; Spring is 125).  They are not like for like: the hand-written
  versions solve the 32-state problem, with the map in the code, and have no file loading or tests (some take a start state on the
  command line), so Claude's versions do more work for their lines.
- **Median** is the median over three invocations of `./run.sh`, each of which reports its own median of 10 runs of the
  route finder, on the same machine as above.  Every route was checked
  independently against `states.json`: it starts at `wdc`, visits all 49 regions once, and uses only real borders.

What stands out:

- Nearly every session reached the same approach without being told.  Nine of the thirteen (C++, Dart, Go, Haskell, Java, Python, Ruby, Scala and Typescript) name Warnsdorff's rule in
  their code or comments (always try next the neighbour with the fewest unvisited neighbours), and all thirteen mention dead-end or reachability
  checks.  All of them also turn the state codes into small integers and track the visited states in a bit mask or a flat array.  Because the search is so well guided,
  twelve of the thirteen find a route in under a millisecond (Python, at 1.12 ms, is the exception), against tens of milliseconds for
  the hand-written versions above, which try neighbours in the order of the data.
- Crystal and Rust (0.02 ms), Go (0.03), C++ (0.04) and Dart (0.06) were fastest, and Python (1.12), Scala (0.69), Elixir (0.62) and Haskell (0.48) slowest.  At these speeds the
  figures are partly measurement noise, since the programs print two decimal places of a millisecond, so differences of a few hundredths of a millisecond should not be read as meaningful.
- Elixir was the only session to add concurrency unasked.  By default it races as many search tasks as there are scheduler threads (8 here), each with a different seed, and takes the first answer,
  so it uses all the cores while the others use one.  That may account for part of its 0.62 ms.
- Claude's solutions are longer than the hand-written ones in every language except C++, by 1.4 to 2.8 times.  Ruby (131 lines) and Scala (138) are the shortest and Java (339) and Rust (320)
  the longest, which is about the same spread, roughly 2.6 to 1, as the hand-written versions.  Java and C++ wrote their own JSON parsers (237 and 230 lines, not counted above), as neither has one in the standard
  library.  Rust and Scala used an outside library (`serde_json` and `ujson`), as the task allowed where the language has none.
- Sessions took between 1.1 and 2.7 minutes and 10,559 to 19,591 output tokens, costing $0.22 to $0.40.  Python and Ruby were the cheapest and Crystal the dearest, where a linker error
  (a missing `libpcre2`) took extra turns to fix.  Every session wrote tests, between 134 and 326 lines.
- Running the task again changed the times of some languages a lot.  In the first run, with one thread, Haskell took 0.06 ms against 0.48 now, Scala 0.28 against 0.69, and Dart 0.16 against 0.06 (the
  task also differed, by the threading requirement).  Only C++, Crystal, Go and Rust were at the front both times (0.01 to 0.04 ms), and Python was the slowest both times.  With one run per
  language, the order of the middle of the field says more about each session's choices than about the language.

The sessions were told to ignore the rest of the repository, but this was not enforced.  Six of the thirteen (C#, C++, Go, Haskell, Rust and Scala) listed the repository's
top-level directory or its parent, so they could see the names of the other directories, though none read a file from them.

**The first run, with threads.**  The first run of the experiment also asked each program to accept a `--threads N` option and use several cores.  Its results are in the git
history (commit `5d6bda6`).  The thirteen sessions used 250,448 output tokens, cost $5.04 and took 53 minutes.  Running with 8 threads was slower than with one in 11 of the 13
languages, and the same in C++ and Rust, which only start threads if a short single-threaded attempt fails.  The search takes microseconds, so starting threads or processes cost more
than it saved: Ruby's forked workers took 14.4 ms against 0.15 ms for one.  The requirement was therefore dropped and the experiment rerun.  In that run the Ruby session also stalled once, benchmarking its parallel code on
large synthetic mazes with a ten minute timeout, and had to be stopped and rerun.

# Conclusions

Probably my biggest takeaway is that the algorithm implementation has to fit the language. Using an approach that fits interpreted languages like Python or Ruby and
relies heavily on Maps (aka as Hashes) does not translate very directly to other languages.

Expressiveness of the languages is less of a distinguishing feature than I had expected.

Everything else being equal, I would probably choose typescript to implement a concept.

### What the Claude experiment added

The experiment above (Claude writing every version from scratch) agrees with the first point and adds some of its own.  These are
written from the figures in that section, so adjust the wording to suit.

- **The approach mattered far more than the language.**  Given only the problem, Claude reached the same method in every language: try the
  neighbour with the fewest onward moves first (Warnsdorff's rule, named in 9 of the 13), and give up on a branch once the remaining states can no
  longer form a path.  All 13 also tracked the visited states with small integers in a bit mask or a flat array,
  not the name-keyed maps and sets that most of the hand-written versions use.  The effect is large: Python went from 75 ms to 1.1 ms, Ruby from 62 ms to 0.11 ms
  and Go from 33 ms to 0.03 ms, on a bigger problem.  (These are not strictly comparable, since the two problems and the way they are timed differ, but the
  size of the gap is not in doubt.)  Once the approach is right, the choice of language is worth around a millisecond.
- **The same design worked in every language.**  The differences were in the details: how much code it took, and what each language offered for the loader and for concurrency.  This qualifies the first point above, in that the design that worked best was not tied to the idioms of
  any one language, and it worked in Python and Ruby as well as in the compiled languages.
- **Threads were not worth it.**  In the first run, 8 threads were slower than one in 11 of the 13 languages, because the search takes microseconds and starting threads costs more than that.  With the requirement dropped, only
  Elixir used several cores, and it is one of the slower ones.  A multi-core version would only pay off if the problem were hard enough to need it.
- **The effort was similar everywhere, and dropping threads reduced it.**  Each session needed 10,559 to 19,591 output tokens, $0.22 to $0.40 and 1.1 to 2.7 minutes, and produced a route that checks out
  against the map, with tests of 134 to 326 lines.  The first run, with threads, took 250,448 tokens and 53 minutes in total, against 204,262 tokens and 24 minutes now.  The solutions range from 131 lines (Ruby) to 339 (Java), about
  the same spread as the hand-written ones, and are longer than the hand-written versions in every language but C++.
- **Caveats.**  This is one run per language, the sessions were not fully isolated from the rest of the repository (see above), the JIT languages
  (Java, Scala, C#, Dart) were timed over only ten runs, so they may be slightly disadvantaged against the compiled ones, and the same language gave quite different times in the two runs.

# Final Comment
Any benchmark is inherently flawed.  They provide indications rather than
definite answers.  I still think this is a useful comparison.

C#, Rust, Haskell, Scala and Dart have now been added alongside the original languages.

