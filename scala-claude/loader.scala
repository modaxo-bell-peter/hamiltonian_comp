/** Reading and validating the map file. Nothing here knows how routes are found. */
package tour

import java.nio.file.{Files, Path}
import scala.collection.immutable.ListMap
import scala.util.Try

/** A validated map. Borders are mutual, refer only to known regions and never to the region itself.
  * `borders` keeps the order of the file, so searches over it are reproducible.
  */
final case class RegionMap private[tour] (borders: ListMap[String, Vector[String]]):
  def codes: Vector[String] = borders.keys.toVector

  /** The map cut down to the given regions; routes may then only pass through these. */
  def restrict(regions: Iterable[String]): Either[String, RegionMap] =
    val wanted = regions.toSet
    val unknown = regions.filterNot(borders.contains).toVector.distinct
    if unknown.nonEmpty then Left(s"unknown region(s): ${unknown.mkString(", ")}")
    else if wanted.isEmpty then Left("the list of regions is empty")
    else
      Right(RegionMap(borders.collect {
        case (code, next) if wanted(code) => code -> next.filter(wanted)
      }))

object Loader:
  private val Code = "[a-z]{2,3}".r

  def load(path: Path): Either[String, RegionMap] =
    Try(Files.readString(path)).toEither.left
      .map(e => s"cannot read $path: $e")
      .flatMap(parse)

  def parse(text: String): Either[String, RegionMap] =
    for
      root <- Try(ujson.read(text)).toEither.left.map(e => s"invalid JSON: ${e.getMessage}")
      states <- root.objOpt
        .flatMap(_.get("states"))
        .flatMap(_.objOpt)
        .toRight("expected an object with a \"states\" object")
      _ <- Either.cond(states.nonEmpty, (), "\"states\" is empty")
      entries <- traverse(states.toVector)(parseState)
      borders = ListMap.from(entries)
      _ <- traverse(entries)(checkBorders(borders))
    yield RegionMap(borders)

  private def parseState(code: String, value: ujson.Value): Either[String, (String, Vector[String])] =
    for
      _ <- Either.cond(Code.matches(code), (), s"bad region code \"$code\"")
      fields <- value.objOpt.toRight(s"$code: expected an object")
      _ <- fields.get("name").flatMap(_.strOpt).toRight(s"$code: \"name\" must be a string")
      list <- fields.get("borders").flatMap(_.arrOpt).toRight(s"$code: \"borders\" must be an array")
      next <- traverse(list.toVector)(_.strOpt.toRight(s"$code: borders must be strings"))
    yield code -> next

  private def checkBorders(all: Map[String, Vector[String]])(
      code: String,
      next: Vector[String]
  ): Either[String, Unit] =
    def problem(other: String): Option[String] =
      if other == code then Some(s"$code borders itself")
      else
        all.get(other) match
          case None                                => Some(s"$code borders unknown region \"$other\"")
          case Some(back) if !back.contains(code) => Some(s"border $code-$other is not mutual")
          case _                                   => None

    if next.distinct.size != next.size then Left(s"$code lists a border twice")
    else next.iterator.flatMap(problem).nextOption().toLeft(())

  /** Applies `f` to every item, stopping at the first error. */
  private def traverse[A, B](items: Vector[A])(f: A => Either[String, B]): Either[String, Vector[B]] =
    items.foldLeft[Either[String, Vector[B]]](Right(Vector.empty)) { (done, item) =>
      done.flatMap(bs => f(item).map(bs :+ _))
    }
