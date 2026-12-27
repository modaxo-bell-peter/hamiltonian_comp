/**
 * Spreads the search over several worker threads.
 *
 * The top of the search tree is expanded into many partial routes ("tasks").
 * Each worker repeatedly claims the next untried task through a shared counter,
 * so a worker that finishes early simply takes more, and the first to find a
 * route raises a shared flag that stops the rest.
 */
import { once } from "node:events";
import { Worker } from "node:worker_threads";
import { Solver } from "./solver.js";

/** Indices into the Int32Array shared by all the threads. */
export const NEXT_TASK = 0;
export const FOUND = 1;

export interface Job {
  tasks: number[][];
  shared: Int32Array;
}

const TASKS_PER_THREAD = 32;

export class SolverPool {
  private readonly splitter: Solver;
  private readonly workers: Worker[];

  private constructor(neighbours: number[][], workers: Worker[]) {
    this.splitter = new Solver(neighbours);
    this.workers = workers;
  }

  /** Starts `threads` workers and waits until all are ready for work. */
  static async create(neighbours: number[][], threads: number): Promise<SolverPool> {
    const script = new URL("./worker.js", import.meta.url);
    const workers = Array.from({ length: threads }, () => new Worker(script, { workerData: neighbours }));
    await Promise.all(workers.map((worker) => once(worker, "message")));
    return new SolverPool(neighbours, workers);
  }

  /** A route from `start` visiting every region once, or null if there is none. */
  async solve(start: number): Promise<number[] | null> {
    let tasks = [[start]];
    while (tasks.length < this.workers.length * TASKS_PER_THREAD) {
      // All tasks have the same length, so checking the first is enough.
      if (tasks[0].length === this.splitter.size) return tasks[0];
      tasks = tasks.flatMap((task) => this.splitter.extensions(task));
      if (tasks.length === 0) return null;
    }

    const shared = new Int32Array(new SharedArrayBuffer(2 * Int32Array.BYTES_PER_ELEMENT));
    const job: Job = { tasks, shared };
    const replies = await Promise.all(
      this.workers.map(async (worker) => {
        const reply = once(worker, "message");
        worker.postMessage(job);
        const [route] = await reply;
        return route as number[] | null;
      }),
    );
    return replies.find((route) => route !== null) ?? null;
  }

  async close(): Promise<void> {
    await Promise.all(this.workers.map((worker) => worker.terminate()));
  }
}
