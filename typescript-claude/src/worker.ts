/** Worker thread: searches the tasks it claims from each job it is sent. */
import { parentPort, workerData } from "node:worker_threads";
import { FOUND, type Job, NEXT_TASK } from "./parallel.js";
import { Solver } from "./solver.js";

const port = parentPort!;
const solver = new Solver(workerData as number[][]);

port.on("message", ({ tasks, shared }: Job) => {
  const stopped = () => Atomics.load(shared, FOUND) !== 0;
  let route: number[] | null = null;
  while (route === null && !stopped()) {
    const task = Atomics.add(shared, NEXT_TASK, 1);
    if (task >= tasks.length) break;
    route = solver.solve(tasks[task], stopped);
  }
  if (route !== null) Atomics.store(shared, FOUND, 1);
  port.postMessage(route);
});

port.postMessage("ready");
