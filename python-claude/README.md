# Python solution

Needs Python 3.10 or later; standard library only.

```sh
./run.sh                                      # from wdc, all regions
./run.sh --start pa                           # another start
./run.sh --regions wdc,md,va,pa               # only these regions
./run.sh --states other.json --start xy       # another map
python3 -m unittest                           # tests
```

`loader.py` reads and validates the map, `finder.py` searches it and `main.py`
handles arguments, timing and output. The search is described in `finder.py`.
