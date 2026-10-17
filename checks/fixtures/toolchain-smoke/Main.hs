module Main (main) where

import qualified Data.Map.Strict as Map

main :: IO ()
main = putStrLn (Map.findWithDefault "missing" 1 (Map.singleton 1 "toolchain-ok"))
