/** Command line handling and timing. */
package tour

import java.nio.file.Path
import java.util.Locale

object Cli:
  val Usage = "usage: run.sh [--start CODE] [--regions CODE,CODE,...] [--file PATH]"
  val Runs = 10

  final case class Options(
      start: String = "wdc",
      regions: Option[Vector[String]] = None,
      file: Option[String] = None
  )

  def parse(args: List[String], options: Options = Options()): Either[String, Options] =
    args match
      case Nil                        => Right(options)
      case "--start" :: code :: rest  => parse(rest, options.copy(start = code))
      case "--file" :: path :: rest   => parse(rest, options.copy(file = Some(path)))
      case "--regions" :: list :: rest =>
        val codes = list.split(",").iterator.map(_.trim).filter(_.nonEmpty).toVector
        parse(rest, options.copy(regions = Some(codes)))
      case other :: _ => Left(s"bad argument: $other\n$Usage")

  /** The lines to print, or an error message. */
  def run(args: List[String], defaultFile: String): Either[String, Vector[String]] =
    for
      options <- parse(args)
      whole <- Loader.load(Path.of(options.file.getOrElse(defaultFile)))
      map <- options.regions.fold(Right(whole))(whole.restrict)
      _ <- Either.cond(
        map.borders.contains(options.start),
        (),
        s"start region ${options.start} is not among the regions"
      )
    yield
      val (route, millis) = timed(Runs)(Finder.findRoute(map, options.start))
      Vector(
        route.fold("No route exists")(_.mkString("->")),
        String.format(Locale.ROOT, "Median time: %.2f ms", median(millis))
      )

  /** Evaluates `body` the given number of times, returning its last value and each duration in ms. */
  def timed[A](runs: Int)(body: => A): (A, Vector[Double]) =
    val results = Vector.fill(runs) {
      val begin = System.nanoTime()
      val value = body
      (value, (System.nanoTime() - begin) / 1e6)
    }
    (results.last._1, results.map(_._2))

  def median(values: Vector[Double]): Double =
    val sorted = values.sorted
    (sorted((sorted.size - 1) / 2) + sorted(sorted.size / 2)) / 2
