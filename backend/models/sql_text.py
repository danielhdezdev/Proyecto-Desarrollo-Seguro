"""SQL Server NVARCHAR limita unidades UTF-16, no caracteres Unicode de Python."""


def validate_nvarchar(value, max_units):
    if value is None:
        return value
    try:
        units = len(value.encode('utf-16-le')) // 2
    except UnicodeEncodeError:
        raise ValueError('El texto contiene caracteres Unicode inválidos') from None
    if units > max_units:
        raise ValueError(f'El texto excede {max_units} unidades UTF-16 permitidas')
    return value
