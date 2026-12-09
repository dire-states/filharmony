# Builds and tests every filharmony repo checked out in this directory.

REPOS := common wdpost winpost sealer nisealer mcp web

.PHONY: all test clean

all:
	@for r in $(REPOS); do $(MAKE) -C $$r || exit 1; done

# Builds nothing into bin/: a running miner may be using it.
test:
	@for r in $(REPOS); do $(MAKE) -C $$r test || exit 1; done

clean:
	@for r in $(REPOS); do $(MAKE) -C $$r clean || exit 1; done
