import java.nio.charset.StandardCharsets.UTF_8
import java.nio.file.{Files, Path}
import scala.collection.immutable.ListMap
import scala.util.control.NonFatal

/** Reads and validates the map of regions. Nothing here knows how routes are found. */
object Loader:

  /** A validated map. `borders` is symmetric, has no self-loops and only names known codes. */
  final case class RegionMap(borders: ListMap[String, Vector[String]])

  final class InvalidMap(message: String) extends Exception(message)

  def load(path: Path): RegionMap =
    val text =
      try Files.readString(path, UTF_8)
      catch case NonFatal(e) => throw InvalidMap(s"cannot read $path: $e")
    parse(text)

  def parse(text: String): RegionMap =
    val root =
      try ujson.read(text)
      catch case NonFatal(e) => throw InvalidMap(s"invalid JSON: ${e.getMessage}")

    val states = root.objOpt
      .flatMap(_.get("states"))
      .flatMap(_.objOpt)
      .getOrElse(fail("expected an object with a \"states\" object"))

    val borders = ListMap.from(states.iterator.map((code, region) => code -> parseRegion(code, region)))
    val sets = borders.map((code, list) => code -> list.toSet)

    for (code, list) <- borders; other <- list do
      if other == code then fail(s"region '$code' borders itself")
      val back = sets.getOrElse(other, fail(s"region '$code' borders unknown region '$other'"))
      if !back(code) then fail(s"border is not mutual: '$code' lists '$other' but not the reverse")

    RegionMap(borders)

  private def parseRegion(code: String, value: ujson.Value): Vector[String] =
    val region = value.objOpt.getOrElse(fail(s"region '$code' is not an object"))
    if region.get("name").flatMap(_.strOpt).isEmpty then fail(s"region '$code' has no name string")
    val list = region
      .get("borders")
      .flatMap(_.arrOpt)
      .getOrElse(fail(s"region '$code' has no borders array"))
    list.iterator
      .map(_.strOpt.getOrElse(fail(s"region '$code' has a border that is not a string")))
      .toVector
      .distinct

  private def fail(message: String): Nothing = throw InvalidMap(message)
