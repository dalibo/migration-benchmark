-- Primary keys, added after the copy.
ALTER TABLE bigcopy.bigblobs ADD PRIMARY KEY (id);
ALTER TABLE bigcopy.bigclobs ADD PRIMARY KEY (id);
ALTER TABLE bigcopy.smallrows ADD PRIMARY KEY (id);
ALTER TABLE bigcopy.meanrows ADD PRIMARY KEY (id);
