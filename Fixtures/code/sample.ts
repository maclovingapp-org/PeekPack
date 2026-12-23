interface Card {
  readonly id: string;
  title: string;
  weight?: 400 | 500 | 700;
}

type Sheet = Record<string, Card[]>;

export class Press<T extends Card> {
  private queue: T[] = [];

  constructor(private readonly name: string) {}

  enqueue(card: T): number {
    this.queue.push(card);
    return this.queue.length;
  }

  get pending(): ReadonlyArray<T> {
    return this.queue;
  }
}

const press = new Press<Card>("North");
press.enqueue({ id: "a1", title: "Specimen", weight: 700 });
