(^nix eval
--expr 'import ./tests.nix {}'
--impure --json --show-trace)
| from json
| select name data
| update data { select source expected got }
| table --expand 
