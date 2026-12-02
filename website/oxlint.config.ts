import { defineConfig } from 'oxlint';
import solidV2 from 'eslint-plugin-solid/configs/v2';

export default defineConfig({
    jsPlugins: ['eslint-plugin-solid'],
    ignorePatterns: ['**/*.gen.*', 'dist', '.solid', '.output', '.vinxi'],
    env: {
        browser: true,
        node: true,
        es2026: true
    },
    settings: solidV2.settings,
    categories: {
        correctness: 'error'
    },
    rules: {
        ...solidV2.rules,

        // Non-correctness rules from `@eslint/js` recommended
        'no-case-declarations': 'error',
        'no-empty': 'error',
        'no-fallthrough': 'error',
        'no-prototype-builtins': 'error',
        'no-redeclare': 'error',
        'no-regex-spaces': 'error',
        'no-unexpected-multiline': 'error',

        // Non-correctness rules from `typescript-eslint` recommended
        'no-array-constructor': 'error',
        'typescript/ban-ts-comment': 'error',
        'typescript/no-empty-object-type': 'error',
        'typescript/no-explicit-any': 'error',
        'typescript/no-namespace': 'error',
        'typescript/no-require-imports': 'error',
        'typescript/no-unnecessary-type-constraint': 'error',
        'typescript/no-unsafe-function-type': 'error',

        // Best practices
        'array-callback-return': 'error',
        'block-scoped-var': 'error',
        'curly': ['error', 'multi-line'],
        'eqeqeq': 'error',
        'no-alert': 'error',
        'no-console': ['error', { allow: ['warn', 'error'] }],
        'no-div-regex': 'error',
        'no-else-return': 'error',
        'no-eq-null': 'error',
        'no-extend-native': 'error',
        'no-extra-bind': 'error',
        'no-lone-blocks': 'error',
        'no-loop-func': 'error',
        'no-multi-str': 'error',
        'no-new': 'error',
        'no-proto': 'error',
        'no-return-assign': 'error',
        'no-script-url': 'error',
        'no-self-compare': 'error',
        'no-sequences': 'error',
        'no-unmodified-loop-condition': 'error',
        'no-useless-call': 'error',
        'no-useless-concat': 'error',
        'radix': 'error',
        'yoda': 'error',

        // Type-aware best practices (via `oxlint-tsgolint`)
        'typescript/dot-notation': 'error',
        'typescript/only-throw-error': 'error',
        'typescript/prefer-promise-reject-errors': 'warn',
        'typescript/return-await': ['error', 'never'],

        // Variables
        'no-shadow': 'error',

        // Style (non-formatting)
        'no-lonely-if': 'error',
        'no-negated-condition': 'error',
        'no-unneeded-ternary': 'error',
        'one-var': ['error', 'never'],

        // ES6+
        'arrow-body-style': ['error', 'as-needed'],
        'no-duplicate-imports': ['error', { allowSeparateTypeImports: true }],
        'no-template-curly-in-string': 'error',
        'no-useless-computed-key': 'error',
        'no-useless-constructor': 'error',
        'no-var': 'error',
        'prefer-arrow-callback': 'error',
        'prefer-const': ['error', { destructuring: 'all' }],
        'prefer-rest-params': 'error',
        'prefer-spread': 'error',
        'prefer-template': 'error',
        'symbol-description': 'error'
    },
    overrides: [
        {
            files: ['**/*.{js,mjs,cjs,jsx}'],
            rules: {
                'no-undef': 'error',
                'no-undefined': 'error',
                'require-await': 'error'
            }
        },
        {
            files: ['**/*.{ts,tsx,mts,cts}'],
            rules: {
                'solid/jsx-no-undef': ['error', { typescriptEnabled: true }],
                'no-redeclare': 'off'
            }
        }
    ]
});
