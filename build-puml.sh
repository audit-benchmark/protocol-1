#! /bin/bash

# Build puml files in doc/
plantuml doc/

# Move png files to doc/png/
mv doc/*.png doc/png/
