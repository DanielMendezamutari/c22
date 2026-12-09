<?php

namespace Tests;

use Illuminate\Foundation\Testing\TestCase as BaseTestCase;
use Illuminate\Support\Facades\DB;

abstract class TestCase extends BaseTestCase
{
    /**
     * Ejecuta $accion ignorando los CHECK de enums en SQLite (donde algunos valores, como el rol
     * 'cajera', solo se agregan con ALTER en MySQL). En MySQL corre tal cual.
     */
    protected function sinChecksDeEnumEnSqlite(callable $accion): mixed
    {
        if (DB::getDriverName() !== 'sqlite') {
            return $accion();
        }

        DB::statement('PRAGMA ignore_check_constraints = ON');
        try {
            return $accion();
        } finally {
            DB::statement('PRAGMA ignore_check_constraints = OFF');
        }
    }
}
