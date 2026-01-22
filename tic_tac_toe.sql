DROP TABLE IF EXISTS tic_tac_toe_board CASCADE;
DROP TABLE IF EXISTS tic_tac_toe_game_state CASCADE;
DROP FUNCTION IF EXISTS NewGame() CASCADE;
DROP FUNCTION IF EXISTS NextMove(INTEGER, INTEGER) CASCADE;

CREATE TABLE tic_tac_toe_board (
    col_1 VARCHAR(1) DEFAULT NULL,
    col_2 VARCHAR(1) DEFAULT NULL,
    col_3 VARCHAR(1) DEFAULT NULL,
    row_num INTEGER NOT NULL,
    PRIMARY KEY (row_num),
    CHECK (row_num IN (1, 2, 3)),
    CHECK (col_1 IN ('X', 'O', NULL)),
    CHECK (col_2 IN ('X', 'O', NULL)),
    CHECK (col_3 IN ('X', 'O', NULL))
);

CREATE TABLE tic_tac_toe_game_state (
    key VARCHAR(50) PRIMARY KEY,
    value VARCHAR(255)
);

CREATE OR REPLACE FUNCTION NewGame()
RETURNS TABLE(col_1 VARCHAR(1), col_2 VARCHAR(1), col_3 VARCHAR(1))
LANGUAGE plpgsql
AS $$
BEGIN
    DELETE FROM tic_tac_toe_board;
    
    INSERT INTO tic_tac_toe_board (col_1, col_2, col_3, row_num) VALUES
        (NULL, NULL, NULL, 1),
        (NULL, NULL, NULL, 2),
        (NULL, NULL, NULL, 3);
    
    DELETE FROM tic_tac_toe_game_state;
    INSERT INTO tic_tac_toe_game_state (key, value) VALUES
        ('current_player', 'X'),
        ('game_over', 'false'),
        ('winner', NULL),
        ('move_count', '0');
    
    RAISE NOTICE 'New game started!';

	RETURN QUERY
    SELECT b.col_1, b.col_2, b.col_3
    FROM tic_tac_toe_board b
    ORDER BY b.row_num;
END;
$$;

CREATE OR REPLACE FUNCTION CheckGameOver()
RETURNS BOOLEAN
LANGUAGE plpgsql
AS $$
DECLARE
    winner_symbol VARCHAR(1);
    move_count INTEGER;
BEGIN
    winner_symbol := GetWinner();
    
    IF winner_symbol IS NOT NULL THEN
        UPDATE tic_tac_toe_game_state SET value = 'true' WHERE key = 'game_over';
        UPDATE tic_tac_toe_game_state SET value = winner_symbol WHERE key = 'winner';
        RETURN TRUE;
    END IF;
    
    SELECT value::INTEGER INTO move_count FROM tic_tac_toe_game_state WHERE key = 'move_count';
    IF move_count >= 9 THEN
        UPDATE tic_tac_toe_game_state SET value = 'true' WHERE key = 'game_over';
        UPDATE tic_tac_toe_game_state SET value = 'DRAW' WHERE key = 'winner';
        RETURN TRUE;
    END IF;
    
    RETURN FALSE;
END;
$$;

CREATE OR REPLACE FUNCTION GetWinner()
RETURNS VARCHAR(1)
LANGUAGE plpgsql
AS $$
DECLARE
    winner VARCHAR(1);
BEGIN
    -- rows
    SELECT col_1 INTO winner
    FROM tic_tac_toe_board
    WHERE col_1 IS NOT NULL AND col_1 = col_2 AND col_2 = col_3
    LIMIT 1;
    
    IF winner IS NOT NULL THEN
        RETURN winner;
    END IF;
    
    -- columns
    SELECT col_1 INTO winner
    FROM tic_tac_toe_board
    WHERE row_num = 1
      AND col_1 IS NOT NULL
      AND col_1 = (SELECT col_1 FROM tic_tac_toe_board WHERE row_num = 2)
      AND col_1 = (SELECT col_1 FROM tic_tac_toe_board WHERE row_num = 3);
    
    IF winner IS NOT NULL THEN
        RETURN winner;
    END IF;
    
    SELECT col_2 INTO winner
    FROM tic_tac_toe_board
    WHERE row_num = 1
      AND col_2 IS NOT NULL
      AND col_2 = (SELECT col_2 FROM tic_tac_toe_board WHERE row_num = 2)
      AND col_2 = (SELECT col_2 FROM tic_tac_toe_board WHERE row_num = 3);
    
    IF winner IS NOT NULL THEN
        RETURN winner;
    END IF;
    
    SELECT col_3 INTO winner
    FROM tic_tac_toe_board
    WHERE row_num = 1
      AND col_3 IS NOT NULL
      AND col_3 = (SELECT col_3 FROM tic_tac_toe_board WHERE row_num = 2)
      AND col_3 = (SELECT col_3 FROM tic_tac_toe_board WHERE row_num = 3);
    
    IF winner IS NOT NULL THEN
        RETURN winner;
    END IF;
    
    -- diagonals
    SELECT col_1 INTO winner
    FROM tic_tac_toe_board
    WHERE row_num = 1
      AND col_1 IS NOT NULL
      AND col_1 = (SELECT col_2 FROM tic_tac_toe_board WHERE row_num = 2)
      AND col_1 = (SELECT col_3 FROM tic_tac_toe_board WHERE row_num = 3);
    
    IF winner IS NOT NULL THEN
        RETURN winner;
    END IF;
    
    SELECT col_3 INTO winner
    FROM tic_tac_toe_board
    WHERE row_num = 1
      AND col_3 IS NOT NULL
      AND col_3 = (SELECT col_2 FROM tic_tac_toe_board WHERE row_num = 2)
      AND col_3 = (SELECT col_1 FROM tic_tac_toe_board WHERE row_num = 3);
    
    RETURN winner;
END;
$$;

CREATE OR REPLACE FUNCTION NextMove(X INTEGER, Y INTEGER)
RETURNS TABLE(col_1 VARCHAR(1), col_2 VARCHAR(1), col_3 VARCHAR(1))
LANGUAGE plpgsql
AS $$
DECLARE
    current_player VARCHAR(1);
    game_over BOOLEAN;
    winner VARCHAR(1);
    move_count INTEGER;
    current_value VARCHAR(1);
    col_name VARCHAR(10);
BEGIN
    -- coordinates check
    IF X < 1 OR X > 3 OR Y < 1 OR Y > 3 THEN
        RAISE EXCEPTION 'Field exceeded: coordinates must be between 1 and 3. Got X=%, Y=%', X, Y;
    END IF;
    
    -- game over check
    SELECT value::BOOLEAN INTO game_over FROM tic_tac_toe_game_state WHERE key = 'game_over';
    IF game_over THEN
        SELECT value INTO winner FROM tic_tac_toe_game_state WHERE key = 'winner';
        RAISE EXCEPTION 'Game already ended. Winner: %', COALESCE(winner, 'DRAW');
    END IF;
    
    -- current player
    SELECT value INTO current_player FROM tic_tac_toe_game_state WHERE key = 'current_player';
    
    -- cell already occupied check
    col_name := 'col_' || Y;
    EXECUTE format('SELECT %I FROM tic_tac_toe_board WHERE row_num = $1', col_name)
        USING X INTO current_value;
    
    IF current_value IS NOT NULL THEN
        RAISE EXCEPTION 'Cell at position (%, %) is already occupied by %', X, Y, current_value;
    END IF;
    
    EXECUTE format('UPDATE tic_tac_toe_board SET %I = $1 WHERE row_num = $2', col_name)
        USING current_player, X;
    
    -- move count update
    SELECT value::INTEGER INTO move_count FROM tic_tac_toe_game_state WHERE key = 'move_count';
    move_count := move_count + 1;
    UPDATE tic_tac_toe_game_state SET value = move_count::VARCHAR WHERE key = 'move_count';
    
    -- player switch
    IF current_player = 'X' THEN
        UPDATE tic_tac_toe_game_state SET value = 'O' WHERE key = 'current_player';
    ELSE
        UPDATE tic_tac_toe_game_state SET value = 'X' WHERE key = 'current_player';
    END IF;
    
    -- game over check
    IF CheckGameOver() THEN
        SELECT value INTO winner FROM tic_tac_toe_game_state WHERE key = 'winner';
        IF winner = 'DRAW' THEN
            RAISE NOTICE 'Game ended in a DRAW!';
        ELSE
            RAISE NOTICE 'Game ended! Winner: %', winner;
        END IF;
    END IF;
    
    RETURN QUERY
    SELECT b.col_1, b.col_2, b.col_3
    FROM tic_tac_toe_board b
    ORDER BY b.row_num;
END;
$$;
