# Builds the program that answers for a recipe. $1 is the folder for it, $2 one to work in. `kit/` and `recipe/` are from
# https://github.com/ChloeVPin/Bloodcast, `extensions/`, as they are there but without their tests. MIT, see licenses/Bloodcast.txt.
set -e
here="$(cd "$(dirname "$0")" && pwd)"
rm -rf "$2/recipe"
mkdir -p "$2/recipe"
cp -R "$here/kit" "$here/recipe" "$here/package.blood" "$2/recipe/"
cd "$2/recipe"
"${BLOOD:-blood}" build . --release -o "$1/cook"
