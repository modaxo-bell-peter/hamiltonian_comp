package tour

@main def tourMain(args: String*): Unit =
  // run.sh points this at the states.json beside it, so it can be run from any directory.
  val defaultFile = sys.env.getOrElse("TOUR_DATA", "states.json")
  Cli.run(args.toList, defaultFile) match
    case Right(lines) => lines.foreach(println)
    case Left(error) =>
      Console.err.println(error)
      sys.exit(2)
