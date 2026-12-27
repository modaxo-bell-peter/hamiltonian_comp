import java.io.PrintStream
import java.nio.file.{Path, Paths}
import java.util.Locale

object Cli:
  private val Runs = 10

  private val Usage =
    "usage: run.sh [--threads N] [--start CODE] [--regions CODE,CODE,...] [--file PATH]"

  final case class Options(
      threads: Int = 1,
      start: String = "wdc",
      regions: Option[Vector[String]] = None,
      file: Path = Paths.get(sys.props.getOrElse("app.dir", "."), "states.json")
  )

  def parse(args: List[String], options: Options = Options()): Either[String, Options] =
    args match
      case Nil => Right(options)
      case "--threads" :: value :: rest =>
        value.toIntOption.filter(t => t >= 1 && t <= 1024) match
          case Some(t) => parse(rest, options.copy(threads = t))
          case None => Left(s"--threads needs a whole number from 1 to 1024, not '$value'")
      case "--start" :: code :: rest => parse(rest, options.copy(start = code))
      case "--regions" :: list :: rest =>
        val codes = list.split(',').iterator.map(_.trim).filter(_.nonEmpty).toVector
        parse(rest, options.copy(regions = Some(codes)))
      case "--file" :: path :: rest => parse(rest, options.copy(file = Paths.get(path)))
      case other :: _ => Left(s"unknown or incomplete option '$other'")

  def median(values: Seq[Double]): Double =
    val sorted = values.sorted
    (sorted((sorted.size - 1) / 2) + sorted(sorted.size / 2)) / 2

  /** Runs the program and returns its exit status. */
  def run(args: List[String], out: PrintStream, err: PrintStream): Int =
    parse(args) match
      case Left(problem) =>
        err.println(s"$problem\n$Usage")
        2
      case Right(options) =>
        try
          val map = Loader.load(options.file)
          Solver.Graph(map.borders, options.start, options.regions) match
            case Left(problem) =>
              err.println(problem)
              1
            case Right(graph) =>
              report(graph, options.threads, out)
              0
        catch
          case e: Loader.InvalidMap =>
            err.println(e.getMessage)
            1

  private def report(graph: Solver.Graph, threads: Int, out: PrintStream): Unit =
    val runs = Vector.fill(Runs) {
      val begin = System.nanoTime()
      val route = Solver.solve(graph, threads)
      (route, (System.nanoTime() - begin) / 1e6)
    }
    out.println(runs.head._1.fold("No route exists")(_.mkString("->")))
    out.println("Median time: %.2f ms".formatLocal(Locale.ROOT, median(runs.map(_._2))))

@main def hamiltonian(args: String*): Unit =
  val status = Cli.run(args.toList, System.out, System.err)
  if status != 0 then sys.exit(status)
